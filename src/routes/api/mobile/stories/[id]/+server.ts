import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { mobileStory } from '#lib/server/mobile-stories';
export const GET: RequestHandler = async (event) => json(await mobileStory(event));
