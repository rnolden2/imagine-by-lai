import type { PageServerLoad } from './$types';
export const load: PageServerLoad = ({ locals }) => ({ guest: !!locals.guest });
