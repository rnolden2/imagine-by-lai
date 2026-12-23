import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import {
	listMobileSpellingWords,
	addMobileSpellingWord,
	deleteMobileSpellingWord
} from '#lib/server/mobile-spelling-settings';
export const GET: RequestHandler = async (event) => json(await listMobileSpellingWords(event));
export const POST: RequestHandler = async (event) => json(await addMobileSpellingWord(event));
export const DELETE: RequestHandler = async (event) => json(await deleteMobileSpellingWord(event));
