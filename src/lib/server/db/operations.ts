import { randomUUID } from 'node:crypto';
import { type Row, type Store, key, now, later, fail, numeric } from './store';
import { kitchen } from './kitchen';
export async function verifyAccess(s: Store, child: number, device?: string) {
	const profile = await s.one('child_profiles', child);
	if (!profile) fail('CHILD_NOT_FOUND');
	if (device) {
		const d = await s.one('game_devices', device);
		if (!d || d.revoked_at || d.expires_at <= now() || !d.child_ids.includes(child))
			fail('NOT_FOUND');
	}
	return profile;
}
export function dispatch(s: Store, job: Row, story: boolean, delay = 0) {
	s.put(story ? 'app_story_outbox' : 'game_outbox', {
		job_id: job.id,
		payload: { jobId: job.id },
		next_attempt_at: later(delay),
		delivered_at: null
	});
}
export async function execute(s: Store, name: string, p: Row): Promise<unknown> {
	const child = p.p_child,
		id = p.p_id;
	switch (name) {
		case 'wk_rate_limit': {
			const slot = key(p.p_scope),
				old = await s.one('limits', slot);
			const row =
				old && old.until > now() ? old : { id: slot, count: 0, until: later(p.p_seconds) };
			if (row.count >= p.p_limit) return false;
			s.put('limits', { ...row, count: row.count + 1 });
			return true;
		}
		case 'app_record_practice': {
			await verifyAccess(s, child, p.p_device);
			const old = await s.one('practice_receipts', id);
			if (old && old.hash !== p.p_hash) fail('IDEMPOTENCY_CONFLICT');
			if (!old) {
				s.put('practice_receipts', { id, hash: p.p_hash });
				s.put(p.p_kind + '_attempts', {
					...p.p_payload,
					id,
					child_id: child,
					created_at: p.p_occurred_at
				});
			}
			return true;
		}
		case 'app_admin_catalog_counts':
			return {
				storyCount: (await s.rows('stories')).length,
				lessonCount: (await s.rows('lessons')).length,
				spellingWordCount: (await s.rows('spelling_words')).length
			};
		case 'app_practice_summaries': {
			const profiles = await s.rows('child_profiles'),
				result: Row = {};
			for (const kind of ['math', 'spelling']) {
				const attempts = await s.rows(kind + '_attempts'),
					groups = new Map<string, Row>();
				for (const a of attempts) {
					const grade = kind === 'math' ? null : a.grade,
						k = key(a.child_id, a.session_id, grade);
					const g = groups.get(k) ?? {
						child_id: a.child_id,
						child_name: profiles.find((c) => c.id === a.child_id)?.name ?? null,
						session_id: a.session_id,
						...(grade ? { grade } : {}),
						started_at: a.created_at,
						total: 0,
						correct: 0
					};
					g.total++;
					if (a.is_correct) g.correct++;
					if (a.created_at < g.started_at) g.started_at = a.created_at;
					groups.set(k, g);
				}
				result[kind + 'Stats'] = [...groups.values()]
					.sort((a, b) => b.started_at.localeCompare(a.started_at))
					.slice(0, 100);
				result[kind + 'AttemptCount'] = attempts.length;
			}
			return result;
		}
		case 'app_enqueue_story_job': {
			const actor = p.p_device ?? 'parent',
				hash = key(p.p_kind, child, p.p_story, p.p_input);
			if (p.p_device && p.p_kind !== 'create') fail('STORY_ACCESS_DENIED');
			await s.one('locks', 'story_quota');
			s.put('locks', { id: 'story_quota' });
			const requests = await s.rows('app_story_requests');
			const prev = requests.find((r) => r.actor === actor && r.request_key === p.p_key);
			if (prev) {
				if (prev.hash !== hash) fail('IDEMPOTENCY_CONFLICT');
				return (await s.one('app_story_jobs', prev.id)) ?? fail('STORY_JOB_DELETED');
			}
			if (
				requests.filter((r) => r.created_at > later(-3600)).length >= 10 ||
				requests.filter((r) => r.created_at > later(-86400)).length >= 30
			)
				fail('STORY_RATE_LIMIT');
			const story = p.p_story ? await s.one('stories', p.p_story) : null;
			if (p.p_kind === 'regenerate_image' && !story) fail('STORY_NOT_FOUND');
			if (
				story &&
				(await s.rows('app_story_jobs', 'target_story_id', story.id)).some((j) =>
					['queued', 'running'].includes(j.status)
				)
			)
				fail('STORY_GENERATION_BUSY');
			const childId = story?.child_id ?? child ?? null;
			const profile = childId ? await verifyAccess(s, childId, p.p_device) : null;
			if (!profile && p.p_device) fail('CHILD_NOT_FOUND');
			const jobId = randomUUID();
			s.put('app_story_requests', { id: jobId, actor, request_key: p.p_key, hash });
			const job = s.put('app_story_jobs', {
				id: jobId,
				kind: p.p_kind,
				child_id: childId,
				device_id: p.p_device ?? null,
				target_story_id: p.p_story ?? null,
				result_story_id: null,
				stage: story ? 'image' : 'text',
				status: 'queued',
				image_prompt: null,
				lease_token: 0,
				attempts: 0,
				input: { request: p.p_input, profile, story }
			});
			dispatch(s, job, true);
			return job;
		}
		case 'app_reconcile_story_jobs': {
			let count = 0;
			for (const j of await s.rows('app_story_jobs'))
				if (
					(j.status === 'running' && j.lease_until < now()) ||
					(j.status === 'queued' && j.updated_at < later(-600))
				) {
					if ((await s.rows('app_story_outbox', 'job_id', j.id)).some((o) => !o.delivered_at))
						continue;
					dispatch(s, s.put('app_story_jobs', { ...j, status: 'queued' }), true);
					if (++count === 50) break;
				}
			return count;
		}
		// Preserve the image library across a fresh database and story deletions.
		case 'app_schedule_story_image_cleanup':
			return true;
		case 'app_claim_story_image_cleanup':
			return null;
	}
	if (name.startsWith('wk_')) return kitchen(s, name, p);
	const table = 'app_story_jobs',
		j = await s.one(table, id);
	if (!j || !['running', 'queued'].includes(j.status)) return null;
	const save = (patch: Row) => s.put(table, { ...j, ...patch });
	const stop = (error_code: string) =>
		save({ status: j.result_story_id ? 'partial' : 'failed', error_code });
	if (name === 'app_cancel_story_job') {
		if (p.p_device && j.device_id !== p.p_device) fail('STORY_ACCESS_DENIED');
		return save({ status: 'cancelled' });
	}
	if (j.device_id) {
		try {
			await verifyAccess(s, j.child_id, j.device_id);
		} catch (e) {
			if (!(e instanceof Error && e.message === 'NOT_FOUND')) throw e;
			stop('STORY_ACCESS_DENIED');
			return null;
		}
	}
	if (name === 'app_claim_story_job') {
		if (j.status === 'running' && j.lease_until > now()) return null;
		if (j.attempts >= 3 || j.created_at < later(-86400)) {
			stop('ATTEMPTS_EXHAUSTED');
			return null;
		}
		return save({
			status: 'running',
			lease_token: j.lease_token + 1,
			lease_until: later(180),
			attempts: j.attempts + 1
		});
	}
	if (j.status !== 'running' || j.lease_token !== p.p_token || j.lease_until <= now()) return null;
	const object = 'imagine-by-lai/story-images/jobs/' + id + '.png';
	switch (name) {
		case 'app_reserve_story_provider': {
			if (j.stage !== p.p_stage) return false;
			const uses = await s.rows('app_story_provider_attempts');
			if (
				uses.some(
					(a) =>
						a.job_id === id &&
						a.stage === j.stage &&
						(a.provider === p.p_provider || a.token !== p.p_token)
				)
			)
				fail('UNCERTAIN_PROVIDER_RESULT');
			if (uses.filter((a) => a.created_at > later(-86400)).length >= 120) fail('BUDGET_EXCEEDED');
			s.put('app_story_provider_attempts', {
				job_id: id,
				stage: j.stage,
				provider: p.p_provider,
				token: p.p_token
			});
			return true;
		}
		case 'app_save_story_text': {
			if (
				j.stage !== 'text' ||
				p.p_content.trim().length < 100 ||
				Buffer.byteLength(p.p_content) > 100000
			)
				fail('INVALID_OUTPUT');
			const storyId = numeric();
			if (await s.one('stories', storyId)) fail('DUPLICATE');
			const create = j.kind === 'create';
			if (!create)
				s.put('image_prompts', {
					id: j.input.request.source_object,
					prompt: j.input.request.prompt
				});
			s.put('stories', {
				id: storyId,
				child_id: j.child_id,
				prompt: j.input.request.prompt,
				content: p.p_content,
				grade_level: j.input.profile?.grade ?? '1',
				image_url: null,
				image_object_name: create ? null : j.input.request.source_object
			});
			const saved = save({
				result_story_id: storyId,
				image_prompt: p.p_image_prompt,
				attempts: 0,
				stage: create ? 'image' : 'text',
				status: create ? 'queued' : 'succeeded'
			});
			if (create) dispatch(s, saved, true);
			return true;
		}
		case 'app_story_output_for_upload':
			return j.stage === 'image' ? object : null;
		case 'app_finish_story_image': {
			const story = await s.one('stories', j.result_story_id ?? j.target_story_id);
			if (
				!story ||
				j.stage !== 'image' ||
				(story.image_object_name ?? null) !== (j.input.story?.image_object_name ?? null)
			) {
				stop('STORY_CHANGED');
				return false;
			}
			s.put('image_prompts', { id: object, prompt: story.prompt });
			s.put('stories', { ...story, image_object_name: object, image_url: null });
			save({ status: 'succeeded', result_story_id: story.id });
			return true;
		}
		case 'app_fail_story_job':
			stop(p.p_code);
			return true;
		default:
			fail('UNKNOWN_OPERATION');
	}
}
