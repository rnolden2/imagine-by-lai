import { page } from 'vitest/browser';
import { expect, it } from 'vitest';
import { render } from 'vitest-browser-svelte';
import Page from './+page.svelte';
import bank from '#lib/slt.json';

it('has 15 distinct, explained questions per grade with distinct choices', () => {
	expect(Object.keys(bank)).toEqual([
		'TK',
		'K',
		'Grade 1',
		'Grade 2',
		'Grade 3',
		'Grade 4',
		'Grade 5'
	]);
	const prompts = new Set<string>();
	for (const [grade, rows] of Object.entries(bank)) {
		expect(rows).toHaveLength(15);
		for (const q of rows) {
			expect(prompts.has(q.prompt)).toBe(false);
			prompts.add(q.prompt);
			const options = [q.answer, ...q.alternatives];
			expect(options.every((o) => o.trim())).toBe(true);
			expect(new Set(options).size).toBe(options.length);
			expect(options).toHaveLength(['TK', 'K'].includes(grade) ? 2 : 3);
			expect(q.why.trim()).toBeTruthy();
		}
	}
});

it('scores each round once, explains mistakes and deals every prompt before replay', async () => {
	await render(Page);
	const button = (name: string | RegExp) =>
		page.getByRole('button', { name, exact: typeof name === 'string' });
	await button('TK').click();
	const remaining = new Set(bank.TK);
	for (let i = 0; i < 15; i++) {
		const prompt = page.getByRole('heading', { level: 2 }).element().textContent;
		const q = bank.TK.find((row) => row.prompt === prompt)!;
		expect(remaining.delete(q)).toBe(true);
		const choice = i === 0 ? q.alternatives[0] : q.answer;
		const selected = button(/^[12]\. /).filter({ hasText: choice });
		await selected.click();
		await expect.element(selected).toBeDisabled();
		await expect.element(page.getByText(q.why, { exact: true })).toBeVisible();
		if (i % 5 === 4) {
			await button(/See results/).click();
			await expect
				.element(page.getByText(new RegExp((i === 4 ? 4 : 5) + ' out of 5')))
				.toBeVisible();
			await button(i === 14 ? /Play again/ : /Next round/).click();
		} else await button(/Next question/).click();
	}
	await button('Change grade').click();
	await button('Grade 5').click();
	expect(button(/^[123]\. /).elements()).toHaveLength(3);
});
