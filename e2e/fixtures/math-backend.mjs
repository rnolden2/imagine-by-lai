// Preloaded only by playwright.math.config.ts. No production database is contacted.
import { randomUUID } from 'node:crypto';
if (!/^(127\.0\.0\.1|localhost):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? ''))
	throw Error('A local Firestore emulator is required.');
process.env.IMAGINE_TEST_NAMESPACE = randomUUID();
const { atomic } = await import('../../src/lib/server/db/store.ts');
// Math and settings do not need the image bucket during these tests.
process.env.GCS_BUCKET_NAME = '';
const children = [
	{ id: 1, name: 'Alex', grade: '1', gender: 'boy' },
	{ id: 2, name: 'Sam', grade: 'K', gender: 'girl' },
	{ id: 3, name: 'Save Failure', grade: '1', gender: 'boy' }
].map((child) => ({
	...child,
	character_description: null,
	story_themes: [],
	story_length_minutes: 5,
	internal_billing_reference: 'SENSITIVE_BILLING_SENTINEL'
}));
const settings = new Map(
	children.map(({ id }) => [
		id,
		{
			id,
			child_id: id,
			operations: ['addition'],
			config: { maxNumber: 10, time: { minuteStep: 15 } },
			updated_at: '2026-01-01T00:00:00Z',
			internal_operator_cost: 'SENSITIVE_COST_SENTINEL'
		}
	])
);

const stories = [
	{
		id: 1,
		child_id: 1,
		prompt: 'Alex story',
		content:
			'# A safe story\n\n<script>window.storyScriptRan=true</script><img src=x onerror="window.storyScriptRan=true"><p onclick="window.storyScriptRan=true">Hello **friend**.</p>',
		image_url: null,
		grade_level: '1',
		internal_provider_metadata: 'SENSITIVE_PROVIDER_SENTINEL'
	},
	{
		id: 2,
		child_id: 2,
		prompt: 'Sam private story',
		content: 'Sam private story text',
		image_url: null,
		grade_level: 'K',
		internal_provider_metadata: 'SENSITIVE_PROVIDER_SENTINEL'
	},
	{
		// Firestore applies the admin "has an image" filter, so the story
		// maintenance list needs one illustrated story.
		id: 3,
		child_id: 1,
		prompt: 'Alex illustrated story',
		content: 'Alex illustrated story text',
		image_url: null,
		image_object_name: 'imagine-by-lai/story-images/fixture.png',
		grade_level: '1',
		created_at: '2026-01-01T00:00:00Z',
		internal_provider_metadata: 'SENSITIVE_PROVIDER_SENTINEL'
	}
];

await atomic(async (store) => {
	for (const row of children) store.put('child_profiles', row);
	for (const row of settings.values()) store.put('math_settings', row);
	for (const row of stories) store.put('stories', row);
});

// Simulate a failed Firestore write only for the dedicated retry fixture.
const { Transaction } = await import('@google-cloud/firestore');
const set = Transaction.prototype.set;
Transaction.prototype.set = function (ref, data, ...args) {
	if (
		process.env.MATH_BROWSER_TEST === '1' &&
		ref.parent.id === 'math_settings' &&
		data.child_id === 3
	)
		throw Error('Fixture write rejected');
	return set.call(this, ref, data, ...args);
};
