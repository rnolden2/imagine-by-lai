import './math-backend.mjs';
import fs from 'node:fs/promises';
import { atomic } from '../../src/lib/server/db/store.ts';
import { createHash } from 'node:crypto';
await import('../../scripts/word-kitchen/install.mjs');
await atomic(async (store) => {
	if (process.env.WORD_KITCHEN_BROWSER_QUOTA_TEST === '1')
		for (let i = 1; i <= 5; i++) {
			const r = store.put('game_generation_requests', { child_id: 1 });
			store.put('game_generation_jobs', {
				...r,
				input: { favoriteName: 'Quota fixture ' + i },
				stage: 'planning',
				checkpoint: {},
				status: 'failed',
				error_code: i === 1 ? 'AI_PROVIDERS_FAILED' : null
			});
		}
	const seed = JSON.parse(await fs.readFile('resources/word-kitchen/seed.json', 'utf8'));
	if (process.env.WORD_KITCHEN_BROWSER_SHARED_TEST === '1') {
		const recipe = {
			...seed.recipes[0].definition,
			recipeId: '33333333-3333-4333-a333-333333333333',
			revisionId: '44444444-4444-4444-a444-444444444444',
			title: 'Shared Garden Salad',
			gradeBand: { min: '6', max: '8' }
		};

		store.put('game_recipes', {
			id: recipe.recipeId,
			origin: 'generated',
			child_id: 1,
			published_revision_id: recipe.revisionId
		});
		store.put('game_recipe_revisions', {
			id: recipe.revisionId,
			recipe_id: recipe.recipeId,
			revision: 1,
			definition: recipe,
			status: 'published',
			checksum: createHash('sha256').update(JSON.stringify(recipe)).digest('hex')
		});
	}
});
