<script lang="ts">
	import { onDestroy, onMount, tick } from 'svelte';
	import bank from '#lib/slt.json';
	import { browserSpeak, stopSpeaking } from '#lib/tts';

	const size = 5;
	const grades = Object.keys(bank) as (keyof typeof bank)[];
	type Question = (typeof bank.TK)[number];
	let grade = $state<keyof typeof bank>();
	let deck = $state<Question[]>([]);
	let index = $state(0);
	let score = $state(0);
	let chosen = $state('');
	let canSpeak = $state(false);
	let panel: HTMLElement;
	let question = $derived(deck[index]);
	let paused = $state(false);
	let options = $derived(question ? shuffle([question.answer, ...question.alternatives]) : []);
	let nextLabel = $derived(
		index === deck.length
			? 'Play again'
			: paused
				? 'Next round'
				: (index + 1) % size === 0
					? 'See results'
					: 'Next question'
	);
	onMount(() => {
		canSpeak = !!window.speechSynthesis;
	});
	onDestroy(stopSpeaking);

	function shuffle<T>(items: T[]) {
		for (let i = items.length - 1; i > 0; i--) {
			const j = Math.floor(Math.random() * (i + 1));
			[items[i], items[j]] = [items[j], items[i]];
		}
		return items;
	}

	function focusPanel() {
		stopSpeaking();
		void tick().then(() => panel?.focus());
	}

	function start(level?: keyof typeof bank) {
		grade = level;
		deck = level ? shuffle([...bank[level]]) : [];
		index = score = 0;
		paused = false;
		chosen = '';
		focusPanel();
	}

	function advance() {
		if (paused) {
			if (index === deck.length) return start(grade);
			paused = false;
			score = 0;
		} else {
			index++;
			chosen = '';
			paused = index % size === 0;
		}
		focusPanel();
	}

	function listen() {
		stopSpeaking();
		browserSpeak(
			chosen
				? question.answer + '. ' + question.why
				: question.prompt + ' ' + options.map((option, i) => i + 1 + '. ' + option + '.').join(' '),
			grade === 'TK' || grade === 'K'
		);
	}
</script>

<svelte:head><title>SLT · System Level Thinking</title></svelte:head>
<section class="mx-auto max-w-2xl px-4 py-8 text-slate-900">
	<div class="mb-6 flex items-center gap-3">
		<span class="rounded-2xl bg-purple-800 p-3 font-black tracking-wider text-white">SLT</span>
		<h1 class="text-2xl font-extrabold">System Level Thinking</h1>
	</div>
	<div
		bind:this={panel}
		tabindex="-1"
		class="rounded-3xl border border-purple-100 bg-white p-5 shadow-sm outline-none sm:p-8"
	>
		{#if !grade}
			<h2 class="text-3xl font-bold">What changes next?</h2>
			<p class="my-4 text-lg">
				A system is a group of parts that work together. Change one part and see what happens to the
				others.
			</p>
			<p class="mb-4 font-semibold text-purple-900">Pick your grade · 3 rounds of 5 questions</p>
			<div class="grid grid-cols-2 gap-3 sm:grid-cols-3">
				{#each grades as level (level)}
					<button
						onclick={() => start(level)}
						class="rounded-2xl bg-purple-100 p-5 text-xl font-bold text-purple-950 hover:bg-purple-200"
						>{level}</button
					>
				{/each}
			</div>
		{:else}
			<div class="mb-4 flex items-center justify-between font-bold text-purple-900">
				<span
					>{grade} · Round {Math.ceil((index + (paused ? 0 : 1)) / size)} of {deck.length /
						size}</span
				>
				<button class="p-2 underline" onclick={() => start()}>Change grade</button>
			</div>
			{#if paused}
				<h2 class="text-3xl font-bold">
					{index === deck.length ? 'All rounds complete!' : 'Round complete!'}
				</h2>
				<p class="my-5 text-xl">You got {score} out of {size} right this round.</p>
				<p>Can you tell someone how one change led to another?</p>
			{:else}
				<div class="mb-4 flex items-center justify-between">
					<span class="font-semibold">Question {(index % size) + 1} of {size}</span>
					{#if canSpeak}<button
							onclick={listen}
							class="rounded-full bg-sky-100 px-4 py-3 font-bold text-sky-900"
							>🔊 {chosen ? 'Hear why' : 'Listen'}</button
						>{/if}
				</div>
				<span aria-hidden="true" class="text-5xl">{question.icon}</span>
				<h2 class="my-5 text-2xl font-bold">{question.prompt}</h2>
				<div class="grid gap-3">
					{#each options as option, i (option)}
						<button
							aria-label={`${i + 1}. ${option}`}
							disabled={!!chosen}
							onclick={() => {
								if (chosen) return;
								stopSpeaking();
								chosen = option;
								if (option === question.answer) score++;
							}}
							class="flex items-center gap-3 rounded-2xl border-2 p-4 text-left text-lg font-semibold {chosen &&
							option === question.answer
								? 'border-teal-600 bg-teal-50'
								: chosen === option
									? 'border-amber-500 bg-amber-50'
									: 'border-purple-100 enabled:hover:bg-purple-50'}"
						>
							<span class="rounded-full bg-purple-100 px-3 py-1 text-purple-950">{i + 1}</span
							>{option}
						</button>
					{/each}
				</div>
				<div role="status">
					{#if chosen}
						<div class="mt-5 rounded-2xl bg-teal-50 p-4 text-lg text-teal-950">
							<strong
								>{chosen === question.answer
									? 'You got it!'
									: 'Good try! The answer is “' + question.answer + '”.'}</strong
							>
							<p>{question.why}</p>
						</div>
					{/if}
				</div>
			{/if}
			{#if paused || chosen}
				<button
					class="mt-5 w-full rounded-2xl bg-purple-800 p-4 text-lg font-bold text-white hover:bg-purple-900"
					onclick={advance}>{nextLabel} →</button
				>
			{/if}
		{/if}
	</div>
</section>

<style>
	button:enabled {
		cursor: pointer;
	}
</style>
