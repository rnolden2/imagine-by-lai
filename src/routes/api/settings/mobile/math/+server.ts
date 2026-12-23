import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import { saveMobileMath } from '#lib/server/mobile-parent';
export const POST: RequestHandler = async (event) => json(await saveMobileMath(event));
