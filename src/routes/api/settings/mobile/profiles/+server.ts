import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import {
	listMobileProfiles,
	saveMobileProfile,
	deleteMobileProfile
} from '#lib/server/mobile-parent';
export const GET: RequestHandler = async (event) => json(await listMobileProfiles(event));
export const POST: RequestHandler = async (event) =>
	json(await saveMobileProfile(event), { status: 201 });
export const PATCH: RequestHandler = async (event) => json(await saveMobileProfile(event));
export const DELETE: RequestHandler = async (event) => json(await deleteMobileProfile(event));
