import type { User } from '#lib/types';

// Guest choices exist only in the page. Persisted child IDs are always positive.
export const guestUsers: User[] = ['K', '1', '2', '3', '4', '5', '6', '7', '8'].map(
	(grade, index) => ({
		id: -1 - index,
		name: grade === 'K' ? 'Kindergarten' : 'Grade ' + grade,
		grade,
		gender: 'girl',
		character_description: null,
		story_themes: [],
		story_length_minutes: 5
	})
);
