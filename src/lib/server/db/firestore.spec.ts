import { randomUUID } from 'node:crypto';
import { it, expect, vi } from 'vitest';
import { getDatabase } from './index';
import { database } from './store';
it.runIf(/^127\.0\.0\.1:\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? ''))(
	'persists a recovered story once with the edited prompt, and replays game events safely',
	async () => {
		vi.stubEnv('IMAGINE_TEST_NAMESPACE', randomUUID());
		const db = await getDatabase();
		expect(database().databaseId).toBe('hazel');
		const input = {
			prompt: 'A fox goes sailing',
			source_object: 'imagine-by-lai/story-images/fox.png'
		};
		const args = {
			p_key: randomUUID(),
			p_kind: 'from_image',
			p_input: input,
			p_child: null,
			p_device: null,
			p_story: null
		};
		const start = () => db.rpc('app_enqueue_story_job', args);
		const [first, second] = await Promise.all([start(), start()]);
		expect(first.error).toBeNull();
		expect(second.data.id).toBe(first.data.id);
		const p_id = first.data.id;
		const claim = await db.rpc('app_claim_story_job', { p_id });
		expect(claim.data.input.request).toEqual(input);
		const save = {
			p_id,
			p_token: claim.data.lease_token,
			p_content: 'The fox sailed home. '.repeat(10),
			p_image_prompt: null
		};
		expect((await db.rpc('app_save_story_text', save)).data).toBe(true);
		expect((await db.rpc('app_save_story_text', save)).data).toBeNull();
		expect((await db.from('stories').select('prompt,image_object_name')).data).toEqual([
			{ prompt: input.prompt, image_object_name: input.source_object }
		]);
		const profile = await db.from('child_profiles').insert({ name: 'Test' }).select('id').single();
		const child = profile.data.id,
			recipe = randomUUID(),
			revision = randomUUID();
		await db.from('game_recipes').insert({ id: recipe });
		await db
			.from('game_recipe_revisions')
			.insert({ id: revision, recipe_id: recipe, status: 'published' });
		const session = randomUUID();
		const started = await db.rpc('wk_start_session', {
			p_id: session,
			p_child: child,
			p_revision: revision,
			p_preferences: 0,
			p_key: randomUUID(),
			p_device: null,
			p_preview: false,
			p_state: {},
			p_snapshot: { grade: 'K', steps: [[1, 2]] }
		});
		expect(started.error).toBeNull();
		const event = {
			p_session: session,
			p_child: child,
			p_event: randomUUID(),
			p_hash: 'event',
			p_sequence: 0,
			p_state: { status: 'completed', points: 4 },
			p_evidence: []
		};
		const play = () => db.rpc('wk_apply_event', event);
		const [a, b] = await Promise.all([play(), play()]);
		expect(a.data.sequence).toBe(1);
		expect(b.data).toEqual(a.data);
		expect((await db.rpc('wk_parent_point_totals')).data).toEqual([{ child_id: child, points: 4 }]);
	},
	30000
);
