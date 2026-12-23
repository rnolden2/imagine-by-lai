import { guestUsers } from './guest-practice';
import { getDatabase, getDatabaseErrorMessage, throwFirestoreError } from '#lib/server/db';
import { error as kitError, type RequestEvent } from '@sveltejs/kit';
import type { MathSettings, User } from '#lib/types';
import { access } from './games/authorization';

type PracticeUser = Pick<User, 'id' | 'name' | 'grade' | 'gender'>;

export async function loadMathPractice(event: RequestEvent) {
	if (event.locals?.guest) return { guest: true, users: guestUsers, mathSettings: [] };
	const scope = await access(event);
	let usersResult: PracticeUser[] | null = null;
	let settingsResult: MathSettings[] | null = null;

	try {
		const database = await getDatabase();
		const [usersResponse, settingsResponse] = await Promise.all([
			database
				.from('child_profiles')
				.select('id,name,grade,gender')
				.in('id', scope.childIds)
				.order('name', { ascending: true }),
			database
				.from('math_settings')
				.select('id,child_id,operations,config,updated_at')
				.in('child_id', scope.childIds)
				.order('child_id', { ascending: true })
		]);

		if (usersResponse.error) throwFirestoreError('loading child profiles', usersResponse.error);
		if (settingsResponse.error)
			throwFirestoreError('loading math settings', settingsResponse.error);
		usersResult = usersResponse.data;
		settingsResult = settingsResponse.data;
	} catch (error) {
		throw kitError(503, getDatabaseErrorMessage(error));
	}

	const users = (usersResult ?? []).map((user) => ({
		...user,
		user_id: user.id
	})) as unknown as User[];
	const mathSettings = (settingsResult ?? []).map((settings) => ({
		...settings,
		user_id: settings.child_id,
		config: settings.config ?? {}
	})) as unknown as MathSettings[];

	return { guest: false, users, mathSettings };
}
