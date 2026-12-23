import { json } from '@sveltejs/kit';
import { listManagedImages } from '#lib/server/mobile-story-admin';
import type { RequestHandler } from './$types';
export const GET: RequestHandler = async (event) =>
	json(await listManagedImages(event), { headers: { 'Cache-Control': 'private,no-store' } });
