import { error, type RequestEvent } from '@sveltejs/kit';
import { z } from 'zod';
import { requireParent, checkResult, childIdSchema } from './games/common';
import { requireOrigin, readBody } from './request';
import { gradeSchema } from './profile-validation';
import { getDatabase } from './db';
import { GRADE_WORD_LISTS } from './spelling-words';
const wordSchema = z
	.string()
	.trim()
	.min(1)
	.max(80)
	.regex(/^[\p{L}\p{M}' -]+$/u)
	.transform((word) => word.toLowerCase().normalize('NFC'));
export async function listMobileSpellingWords(event: RequestEvent) {
	requireParent(event);
	const input = z
		.object({ grade: gradeSchema, offset: z.coerce.number().int().min(0).max(100000).default(0) })
		.safeParse(Object.fromEntries(event.url.searchParams));
	if (!input.success) error(400, 'Choose a supported grade and page.');
	const { grade, offset } = input.data;
	const db = await getDatabase();
	const words =
		checkResult(
			await db
				.from('spelling_words')
				.select('id,word,grade')
				.eq('grade', grade)
				.order('word')
				.order('id')
				.range(offset, offset + 50)
		) ?? [];
	return {
		words: words.slice(0, 50),
		nextOffset: words.length > 50 ? offset + 50 : null,
		builtInWords: GRADE_WORD_LISTS[grade] ?? []
	};
}
export async function addMobileSpellingWord(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const { word, grade } = await readBody(
		event,
		z.object({ word: wordSchema, grade: gradeSchema }).strict(),
		1024
	);
	const db = await getDatabase();
	const existing = checkResult(
		await db
			.from('spelling_words')
			.select('id')
			.eq('grade', grade)
			.ilike('word', word)
			.maybeSingle()
	);
	if (!existing) {
		const result = await db.from('spelling_words').insert({ word, grade });
		if (result.error?.code !== '23505') checkResult(result);
	}
	return { success: true };
}
export async function deleteMobileSpellingWord(event: RequestEvent) {
	requireParent(event);
	requireOrigin(event);
	const { id, grade } = await readBody(
		event,
		z.object({ id: childIdSchema, grade: gradeSchema }).strict(),
		1024
	);
	const db = await getDatabase();
	checkResult(await db.from('spelling_words').delete().eq('id', id).eq('grade', grade));
	return { success: true };
}
