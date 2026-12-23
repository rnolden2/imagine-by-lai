import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { getMobileStoryJob, cancelMobileStoryJob } from '#lib/server/mobile-story-requests';
export const GET: RequestHandler = async (event) => json(await getMobileStoryJob(event));
export const DELETE: RequestHandler = async (event) => json(await cancelMobileStoryJob(event));
