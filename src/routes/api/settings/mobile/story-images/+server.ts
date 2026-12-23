import { json } from '@sveltejs/kit';
import { createMobileStoryImage } from '#lib/server/mobile-story-requests';
import type { RequestHandler } from './$types';
export const POST: RequestHandler = async (event) =>
	json(await createMobileStoryImage(event), { status: 202 });
