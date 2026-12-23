import { loadSpellingPractice } from '#lib/server/spelling-practice';
import type { PageServerLoad } from './$types';
export const load: PageServerLoad = loadSpellingPractice;
