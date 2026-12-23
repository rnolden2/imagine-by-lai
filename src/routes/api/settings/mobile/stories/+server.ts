import { json } from '@sveltejs/kit';
import { listManagedStories, mutateManagedStory } from '#lib/server/mobile-story-admin';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) =>
	json(await listManagedStories(event), { headers: { 'Cache-Control': 'private,no-store' } });
export const PATCH: RequestHandler = async (event) => json(await mutateManagedStory(event));
export const DELETE: RequestHandler = PATCH;
