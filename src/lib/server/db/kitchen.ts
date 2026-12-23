import { type Store, type Row, key, now, later, fail } from './store';
import { dispatch, verifyAccess } from './operations';
const terminal = ['ready_for_preview', 'published', 'failed', 'cancelled', 'needs_parent_input'];
export async function kitchen(s: Store, name: string, p: Row): Promise<unknown> {
	const child = p.p_child,
		id = p.p_id,
		jobs = 'game_generation_jobs',
		assets = 'kitchen_asset_identities',
		revisions = 'game_recipe_revisions';
	const prefs = async (c: number) =>
		(await s.rows('game_child_settings', 'child_id', c))[0]?.revision ?? 0;
	const today = now().slice(0, 10);
	const revoke = async (c: number) => {
		for (const d of await s.rows('game_devices'))
			if (d.child_ids.includes(c)) s.put('game_devices', { ...d, revoked_at: now() });
	};
	switch (name) {
		case 'wk_parent_point_totals': {
			const totals = new Map<number, number>();
			for (const r of await s.rows('game_reward_ledger'))
				totals.set(r.child_id, (totals.get(r.child_id) ?? 0) + r.points);
			return [...totals].map(([child_id, points]) => ({ child_id, points }));
		}
		case 'wk_save_settings': {
			await verifyAccess(s, child);
			if ((await prefs(child)) !== p.p_expected) fail('STATE_CONFLICT');
			await revoke(child);
			return s.put('game_child_settings', {
				id: child,
				child_id: child,
				settings: p.p_settings,
				revision: p.p_expected + 1
			});
		}
		case 'wk_clear_history':
		case 'wk_clear_spelling_history': {
			const ids = new Set(
				child
					? [child]
					: (await s.rows('game_sessions'))
							.filter((r) => !p.p_grade || r.snapshot.grade === p.p_grade)
							.map((r) => r.child_id)
			);
			const sessions = new Set(
				(await s.rows('game_sessions')).filter((r) => ids.has(r.child_id)).map((r) => r.id)
			);
			for (const c of ids) await revoke(c);
			for (const t of [
				'game_sessions',
				'game_session_events',
				'game_attempts',
				'game_reward_ledger',
				'spelling_attempts'
			])
				for (const r of await s.rows(t))
					if (
						sessions.has(t === 'game_sessions' ? r.id : r.session_id) ||
						(t === 'spelling_attempts' && !child && (!p.p_grade || r.grade === p.p_grade))
					)
						s.remove(t, r.id);
			return true;
		}
		case 'wk_start_session': {
			await verifyAccess(s, child, p.p_device);
			const startKey = key(child, p.p_key);
			await s.one('session_starts', startKey);
			s.put('session_starts', { id: startKey, child_id: child });
			const old = (await s.rows('game_sessions', 'child_id', child)).find(
				(r) => r.start_key === p.p_key
			);
			if (old) {
				if (old.request_hash !== p.p_hash || old.device_id !== p.p_device)
					fail('IDEMPOTENCY_CONFLICT');
				return old;
			}
			if ((await prefs(child)) !== p.p_preferences) fail('PREFERENCES_CHANGED');
			const r = await s.one(revisions, p.p_revision);
			const owner = r && (await s.one('game_recipes', r.recipe_id));
			if (
				!r ||
				!owner ||
				owner.archived_at ||
				(p.p_preview ? p.p_device : r.status !== 'published')
			)
				fail('RECIPE_BLOCKED');
			return s.put('game_sessions', {
				id,
				child_id: child,
				device_id: p.p_device,
				recipe_revision_id: r.id,
				preview: p.p_preview,
				start_key: p.p_key,
				request_hash: p.p_hash,
				snapshot: p.p_snapshot,
				state: p.p_state,
				preference_revision: p.p_preferences,
				sequence: 0,
				status: 'active',
				expires_at: later(86400)
			});
		}
		case 'wk_apply_event': {
			const r = await s.one('game_sessions', p.p_session);
			if (!r || r.child_id !== child) fail('NOT_FOUND');
			await verifyAccess(s, child, r.device_id);
			const eventId = key(r.id, p.p_event),
				prev = await s.one('game_session_events', eventId);
			if (prev) {
				if (prev.request_hash !== p.p_hash) fail('IDEMPOTENCY_CONFLICT');
				return prev.response;
			}
			if (r.expires_at <= now()) fail('SESSION_EXPIRED');
			if (r.sequence !== p.p_sequence || !['active', 'paused'].includes(r.status))
				fail('STATE_CONFLICT');
			if ((await prefs(child)) !== r.preference_revision) fail('PREFERENCES_CHANGED');
			const base = { child_id: child, session_id: r.id };
			if (!r.preview) {
				for (const a of p.p_evidence) {
					const attempt = s.put('game_attempts', {
						...base,
						step_id: a.stepId,
						submission: a.submission,
						word: a.word,
						word_id: a.wordId,
						word_source: a.wordSource,
						skill: a.skill,
						mechanic: a.mechanic,
						correct: a.correct,
						assistance: a.assistance,
						review: a.review,
						first_try: a.firstTry
					});
					if (a.skill === 'spelling')
						s.put('spelling_attempts', {
							...base,
							word: a.word,
							grade: r.snapshot.grade,
							attempts_used: a.submission,
							is_correct: a.correct,
							game_attempt_id: attempt.id,
							source: 'word-kitchen',
							mechanic: a.mechanic,
							assistance: a.assistance
						});
				}
				if (p.p_state.status === 'completed')
					s.put('game_reward_ledger', { ...base, id: r.id, points: p.p_state.points });
			}
			const response = s.put('game_sessions', {
				...r,
				state: p.p_state,
				sequence: r.sequence + 1,
				status: p.p_state.status
			});
			s.put('game_session_events', {
				...base,
				id: eventId,
				event_id: p.p_event,
				request_hash: p.p_hash,
				response
			});
			return response;
		}
		case 'wk_generation_quota':
		case 'wk_reset_generation_limit':
		case 'wk_enqueue_job': {
			if (name !== 'wk_generation_quota') {
				await s.one('locks', 'game_quota');
				s.put('locks', { id: 'game_quota' });
			}
			const requests = await s.rows('game_generation_requests');
			let active = requests.filter((r) => r.created_at >= today && !r.reset);
			if (name === 'wk_reset_generation_limit' && !(await s.one('quota_resets', id))) {
				for (const r of active) s.put('game_generation_requests', { ...r, reset: id });
				s.put('quota_resets', { id });
				active = [];
			}
			const used = active.length,
				remaining = Math.max(0, p.p_daily - used);
			if (name !== 'wk_enqueue_job')
				return {
					used,
					limit: p.p_daily,
					remaining,
					resetsAt: new Date(Date.parse(today) + 86400000).toISOString()
				};
			await verifyAccess(s, child);
			const prev = requests.find((r) => r.child_id === child && r.start_key === p.p_key);
			if (prev) {
				if (prev.hash !== p.p_hash) fail('IDEMPOTENCY_CONFLICT');
				return (await s.one(jobs, prev.id)) ?? fail('NOT_FOUND');
			}
			if (!remaining) fail('DAILY_LIMIT');
			if ((await s.rows(jobs)).some((j) => !terminal.includes(j.status))) fail('GENERATION_BUSY');
			if (
				(await s.rows('game_cost_reservations'))
					.filter((r) => r.created_at >= today)
					.reduce((a, r) => a + r.estimated, 0) +
					0.3 >
				5
			)
				fail('BUDGET_EXCEEDED');
			s.put('game_generation_requests', {
				id,
				child_id: child,
				start_key: p.p_key,
				hash: p.p_hash
			});
			s.put('game_cost_reservations', { id: id + ':planning', job_id: id, estimated: 0.3 });
			const j = s.put(jobs, {
				id,
				child_id: child,
				input: p.p_input,
				checkpoint: {},
				stage: 'planning',
				status: 'queued',
				attempts: 0,
				lease_token: 0,
				available_at: now()
			});
			dispatch(s, j, false);
			return j;
		}
		case 'wk_claim_asset':
		case 'wk_publish_asset': {
			const a = (await s.one(assets, p.p_identity)) ?? fail('NOT_FOUND');
			if (name === 'wk_claim_asset') {
				if (a.status === 'ready') return a;
				if (a.lease_expires_at > now()) return null;
				return s.put(assets, {
					...a,
					status: 'generating',
					lease_token: (a.lease_token ?? 0) + 1,
					lease_expires_at: later(300)
				});
			}
			if (a.status !== 'generating' || a.lease_token !== p.p_token || a.lease_expires_at <= now())
				fail('STALE_LEASE');
			s.put('kitchen_asset_revisions', {
				id: p.p_revision,
				identity_id: a.id,
				metadata: p.p_metadata,
				report: p.p_report,
				ready: true
			});
			for (const v of p.p_variants)
				s.put('kitchen_asset_variants', { ...v, object_path: v.path, revision_id: p.p_revision });
			return s.put(assets, { ...a, status: 'ready', ready_revision_id: p.p_revision });
		}
		case 'wk_revise_recipe':
		case 'wk_approve_recipe': {
			const r = (await s.one(revisions, p.p_revision ?? p.p_source)) ?? fail('NOT_FOUND');
			const owner = (await s.one('game_recipes', r.recipe_id)) ?? fail('NOT_FOUND');
			if (r.checksum !== p.p_checksum || owner.archived_at || owner.origin !== 'generated')
				fail('REVISION_CHANGED');
			if ((await prefs(owner.child_id)) !== p.p_preferences) fail('PREFERENCES_CHANGED');
			if (name === 'wk_revise_recipe')
				return s.put(revisions, {
					id: p.p_recipe.revisionId,
					recipe_id: r.recipe_id,
					revision: (await s.rows(revisions, 'recipe_id', r.recipe_id)).length + 1,
					definition: p.p_recipe,
					checksum: p.p_new_checksum,
					status: 'ready_for_preview',
					preference_revision: p.p_preferences
				});
			if (
				owner.child_id !== child ||
				r.status !== 'ready_for_preview' ||
				r.preference_revision !== p.p_preferences
			)
				fail('REVISION_CHANGED');
			s.put(revisions, { ...r, status: 'published' });
			s.put('game_recipes', { ...owner, published_revision_id: r.id });
			for (const j of await s.rows(jobs, 'recipe_id', owner.id))
				s.put(jobs, { ...j, status: 'published' });
			return true;
		}
		case 'wk_reconcile_jobs': {
			for (const j of await s.rows(jobs))
				if (!terminal.includes(j.status) && j.updated_at < later(-600) && !(j.lease_until > now()))
					dispatch(s, s.put(jobs, { ...j, status: 'queued' }), false);
			return true;
		}
		case 'wk_quarantine_assets':
		case 'wk_claim_gc_asset':
			return false;
	}
	const j = await s.one(jobs, p.p_job ?? id);
	if (!j || terminal.includes(j.status)) return null;
	if (name === 'wk_cancel_job') return s.put(jobs, { ...j, status: 'cancelled' });
	if (name === 'wk_claim_job') {
		if (j.available_at > now() || j.lease_until > now()) return null;
		if (j.attempts >= 3) {
			s.put(jobs, { ...j, status: 'failed', error_code: 'ATTEMPTS_EXHAUSTED' });
			return null;
		}
		return s.put(jobs, {
			...j,
			status: 'running',
			lease_token: j.lease_token + 1,
			lease_until: later(300),
			attempts: j.attempts + 1
		});
	}
	if (j.lease_token !== p.p_token || j.status !== 'running' || j.lease_until <= now())
		fail('STALE_LEASE');
	switch (name) {
		case 'wk_heartbeat': {
			if (p.p_asset) {
				const a = await s.one(assets, p.p_asset);
				if (!a || a.lease_token !== p.p_asset_token || a.lease_expires_at <= now()) return false;
				s.put(assets, { ...a, lease_expires_at: later(300) });
			}
			s.put(jobs, { ...j, lease_until: later(300) });
			return true;
		}
		case 'wk_checkpoint_job': {
			const next = s.put(jobs, {
				...j,
				status: p.p_status,
				stage: p.p_stage,
				checkpoint: p.p_checkpoint,
				error_code: p.p_error,
				lease_until: null,
				available_at: later(p.p_delay),
				attempts: p.p_status === 'retry_wait' ? j.attempts : 0
			});
			if (!terminal.includes(next.status)) dispatch(s, next, false, p.p_delay);
			return true;
		}
		case 'wk_reserve_cost': {
			const previous = await s.one('game_cost_reservations', p.p_key);
			if (previous) {
				if (previous.started_at || previous.job_id !== j.id) return false;
				s.put('game_cost_reservations', { ...previous, started_at: now() });
				return true;
			}
			const costs = await s.rows('game_cost_reservations');
			if (
				costs.filter((r) => r.job_id === j.id).reduce((a, r) => a + r.estimated, 0) + p.p_estimate >
					p.p_job_cap ||
				costs.filter((r) => r.created_at >= today).reduce((a, r) => a + r.estimated, 0) +
					p.p_estimate >
					p.p_day_cap
			)
				fail('BUDGET_EXCEEDED');
			s.put('game_cost_reservations', {
				id: p.p_key,
				job_id: j.id,
				estimated: p.p_estimate,
				started_at: now()
			});
			return true;
		}
		case 'wk_store_draft': {
			if ((await prefs(j.child_id)) !== p.p_preferences) fail('PREFERENCES_CHANGED');
			const r = p.p_recipe;
			s.put('game_recipes', { id: r.recipeId, child_id: j.child_id, origin: 'generated' });
			s.put(revisions, {
				id: r.revisionId,
				recipe_id: r.recipeId,
				revision: 1,
				definition: r,
				checksum: p.p_checksum,
				status: 'ready_for_preview',
				preference_revision: p.p_preferences
			});
			s.put(jobs, { ...j, recipe_id: r.recipeId });
			return true;
		}
		default:
			fail('UNKNOWN_OPERATION');
	}
}
