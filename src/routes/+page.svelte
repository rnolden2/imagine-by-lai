<script lang="ts">
	import { resolve } from '$app/paths';
	import type { PageData, ActionData } from './$types';
	import { enhance } from '$app/forms';
	import type { SubmitFunction } from '$app/forms';
	import { onMount } from 'svelte';
	import { theme } from '#lib/stores';
	import LoadingGame from '#lib/components/LoadingGame.svelte';

	export let data: PageData;
	export let form: ActionData;
	const storyThemeOptions = ['space', 'animals', 'travel', 'food', 'fairy-tales', 'superheroes'];
	let isGenerating = false;
	let selectedUserId: number | null = null;
	let selectedStoryThemes: string[] = [];
	let customStoryTheme = '';
	let useNoTheme = false;
	let initializedForUserId: number | null = null;
	let storyRequestKey: string = data.storyRequestKey;
	let pendingStoryKey = '';
	const pendingStorageKey = 'imagine.pending-story-job';

	onMount(() => {
		if (data.guest) return;
		const pending = localStorage.getItem(pendingStorageKey) ?? '';
		if (
			/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(pending)
		) {
			pendingStoryKey = pending;
			storyRequestKey = pending;
		}
	});

	const submitStory: SubmitFunction = ({ formData }) => {
		formData.set('requestKey', storyRequestKey);
		pendingStoryKey = storyRequestKey;
		localStorage.setItem(pendingStorageKey, storyRequestKey);
		isGenerating = true;
		return async ({ update }) => {
			await update();
			isGenerating = false;
		};
	};

	const recoverStory: SubmitFunction = () => {
		isGenerating = true;
		return async ({ update }) => {
			await update();
			isGenerating = false;
		};
	};

	$: selectedUser = data.users.find((user) => user.id === selectedUserId) ?? null;
	$: if (selectedUser?.id !== initializedForUserId) {
		initializedForUserId = selectedUser?.id ?? null;
		selectedStoryThemes = selectedUser?.story_themes ? [...selectedUser.story_themes] : [];
		customStoryTheme = '';
		useNoTheme = false;
	}
	$: effectiveStoryThemes = useNoTheme
		? []
		: [...selectedStoryThemes, ...(customStoryTheme.trim() ? [customStoryTheme.trim()] : [])];

	function selectUser(user: (typeof data.users)[0]) {
		selectedUserId = user.id;
		if (user.gender === 'boy') {
			$theme = 'theme-boy';
		} else {
			$theme = 'theme-girl';
		}
	}

	function clearThemes() {
		useNoTheme = true;
		selectedStoryThemes = [];
		customStoryTheme = '';
	}

	function enableThemes() {
		useNoTheme = false;
	}
</script>

<svelte:head
	><title>{data.guest ? 'Explore' : 'Create a Story'} · Imaginations By Lai</title></svelte:head
>

{#if data.guest}
	<section class="mx-auto max-w-4xl px-6 py-14">
		<h1 class="mb-3 text-4xl font-extrabold text-slate-800">What would you like to explore?</h1>
		<p class="mb-8 text-lg text-slate-600">
			Pick an activity to get started. Guest scores stay in this session.
		</p>
		<div class="grid gap-5 sm:grid-cols-2">
			<a
				href={resolve('/math')}
				class="rounded-3xl bg-indigo-950 p-7 text-white shadow-sm transition hover:-translate-y-1"
			>
				<span aria-hidden="true" class="text-4xl">🔢</span>
				<h2 class="mt-4 text-2xl font-bold">Math</h2>
				<p class="mt-2">Try a number challenge.</p></a
			>
			<a
				href={resolve('/spelling')}
				class="rounded-3xl bg-amber-100 p-7 text-amber-950 shadow-sm transition hover:-translate-y-1"
			>
				<span aria-hidden="true" class="text-4xl">✏️</span>
				<h2 class="mt-4 text-2xl font-bold">Spelling</h2>
				<p class="mt-2">Listen to a word and spell it.</p></a
			>
			<a
				href={resolve('/science')}
				class="rounded-3xl bg-teal-100 p-7 text-teal-950 shadow-sm transition hover:-translate-y-1"
			>
				<span aria-hidden="true" class="text-4xl">🔬</span>
				<h2 class="mt-4 text-2xl font-bold">Science</h2>
				<p class="mt-2">Discover how the world works.</p></a
			>
			<a
				href={resolve('/slt')}
				class="rounded-3xl bg-purple-100 p-7 text-purple-950 shadow-sm transition hover:-translate-y-1"
			>
				<span aria-hidden="true" class="text-4xl">🧩</span>
				<h2 class="mt-4 text-2xl font-bold">SLT · System Level Thinking</h2>
				<p class="mt-2">What changes next? Find the connections.</p></a
			>
			{#if data.gameAvailability.games}
				<a
					href={resolve('/games/space-math')}
					class="rounded-3xl bg-violet-100 p-7 text-violet-950 shadow-sm transition hover:-translate-y-1"
				>
					<span aria-hidden="true" class="text-4xl">🚀</span>
					<h2 class="mt-4 text-2xl font-bold">Space Math</h2>
					<p class="mt-2">Solve problems to visit new planets.</p></a
				>
			{/if}
		</div>
		<p class="mt-8 text-slate-600">
			For personal storybooks and saved progress, a parent can enable this device in <a
				class="font-semibold underline"
				href={resolve('/settings')}>Settings</a
			>.
		</p>
	</section>
{:else}
	<div class="flex min-h-screen flex-col items-center justify-center bg-gray-100 pt-10">
		<!-- User Selection -->
		{#if data.users && data.users.length > 0}
			<div class="mb-8 px-4">
				<h2 class="mb-4 text-center text-xl font-semibold">Who is reading?</h2>
				<div class="flex flex-wrap justify-center gap-4">
					{#each data.users as user (user.id)}
						<button
							on:click={() => selectUser(user)}
							class="min-w-32 rounded-2xl border-4 bg-white px-6 py-4 font-bold text-black shadow transition-all hover:-translate-y-1 hover:shadow-lg"
							class:ring-4={selectedUserId === user.id}
							class:border-primary={selectedUserId === user.id}
							class:border-transparent={selectedUserId !== user.id}
						>
							<span class="block text-lg">{user.name}</span>
							<span class="block text-xs text-gray-500">Grade {user.grade}</span>
						</button>
					{/each}
				</div>
			</div>
		{/if}

		<div class="w-full max-w-xl space-y-6 rounded-2xl bg-white p-8 shadow-md">
			<h1 class="text-primary text-center text-3xl font-bold">Create a New Story</h1>
			{#if selectedUser}
				<div class="bg-primary/10 rounded-xl p-4">
					<p class="font-black text-gray-800">{selectedUser.name}'s story settings</p>
					<p class="text-sm text-gray-600">
						Themes: {effectiveStoryThemes.length > 0 ? effectiveStoryThemes.join(', ') : 'No theme'}
					</p>
					{#if selectedUser.character_description}
						<p class="text-sm text-gray-600">
							Character look: {selectedUser.character_description}
						</p>
					{/if}
				</div>
			{/if}
			<form method="POST" action="?/generateStory" class="space-y-6" use:enhance={submitStory}>
				<input type="hidden" name="requestKey" value={storyRequestKey} />
				{#if selectedUserId !== null}
					<input type="hidden" name="userId" value={selectedUserId} />
				{/if}
				<div>
					<label for="prompt" class="block text-sm font-medium text-gray-700"
						>What should the story be about?</label
					>
					<textarea
						id="prompt"
						name="prompt"
						rows="4"
						class="focus:border-primary focus:ring-primary mt-1 block w-full rounded-xl border-gray-300 shadow-sm sm:text-sm"
						placeholder="An adventurous princess who befriends a friendly dragon..."
						required
						disabled={isGenerating}
					></textarea>
				</div>
				{#if selectedUser}
					<div>
						<div class="mb-2 flex items-center justify-between gap-3">
							<p class="block text-sm font-medium text-gray-700">Story themes</p>
							<button
								type="button"
								class="rounded-full border border-gray-300 px-3 py-1 text-xs font-bold text-gray-700 disabled:opacity-60"
								on:click={clearThemes}
								disabled={isGenerating || useNoTheme}
							>
								No theme
							</button>
						</div>

						{#if useNoTheme}
							<input type="hidden" name="noTheme" value="true" />
						{/if}

						<div class="flex flex-wrap gap-2">
							{#each storyThemeOptions as storyTheme (storyTheme)}
								<label
									class="rounded-full border border-gray-200 px-3 py-2 text-sm font-bold"
									class:opacity-50={useNoTheme}
								>
									<input
										type="checkbox"
										name="storyThemes"
										value={storyTheme}
										class="mr-1"
										bind:group={selectedStoryThemes}
										on:change={enableThemes}
										disabled={isGenerating || useNoTheme}
									/>
									{storyTheme}
								</label>
							{/each}
						</div>
						<label for="customStoryTheme" class="mt-3 block text-sm font-medium text-gray-700">
							Custom theme
						</label>
						<input
							id="customStoryTheme"
							name="customStoryTheme"
							type="text"
							class="focus:border-primary focus:ring-primary mt-1 block w-full rounded-xl border-gray-300 shadow-sm sm:text-sm"
							placeholder="dinosaurs, ocean mystery, music..."
							bind:value={customStoryTheme}
							on:input={enableThemes}
							disabled={isGenerating || useNoTheme}
						/>
						<p class="mt-2 text-xs text-gray-500">
							Leave every theme blank or choose No theme to let the prompt stand on its own.
						</p>
					</div>
				{/if}
				<div>
					<button
						type="submit"
						class="bg-primary focus:ring-primary flex w-full justify-center rounded-2xl border border-black px-4 py-4 text-lg font-black text-black shadow-sm transition-all hover:-translate-y-1 hover:shadow-lg focus:ring-2 focus:ring-offset-2 focus:outline-none disabled:opacity-70"
						disabled={isGenerating}
					>
						Generate Story
					</button>
				</div>
			</form>

			{#if pendingStoryKey && !isGenerating}
				<form
					method="POST"
					action="?/recoverStoryJob"
					use:enhance={recoverStory}
					class="text-center"
				>
					<input type="hidden" name="requestKey" value={pendingStoryKey} />
					<p class="mb-2 text-sm text-gray-600">
						A previous story request may have been accepted before this page lost its response.
					</p>
					<button type="submit" class="font-bold text-teal-800 underline">Check that request</button
					>
				</form>
			{/if}

			{#if form?.error && !isGenerating}
				<p class="text-center text-sm text-red-500">{form.error}</p>
			{/if}
		</div>

		<!-- Recent Stories -->
		{#if data.stories && data.stories.length > 0}
			<div class="mx-auto mt-12 w-full max-w-5xl px-4 pb-12">
				<h2 class="mb-6 text-center text-2xl font-bold">Recently Created Stories</h2>
				<div class="grid grid-cols-1 gap-6 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4">
					{#each data.stories as story (story.id)}
						<a
							href={resolve('/story/[id]', { id: String(story.id) })}
							class="overflow-hidden rounded-lg bg-white shadow-md transition-shadow hover:shadow-xl"
						>
							{#if story.image_url}
								<img
									src={story.image_url}
									alt="Story illustration"
									loading="lazy"
									class="h-40 w-full object-cover"
								/>
							{:else}
								<div class="flex h-40 items-center justify-center bg-indigo-50 text-indigo-900">
									Story ready to read
								</div>
							{/if}
							<div class="p-4">
								<p class="truncate text-sm text-gray-700">"{story.prompt}"</p>
							</div>
						</a>
					{/each}
				</div>
				<nav aria-label="Story library pages" class="mt-6 flex justify-center gap-6">
					{#if data.storyPage > 1}
						<a href={resolve(`/?page=${data.storyPage - 1}`)} class="underline">Newer stories</a>
					{/if}
					{#if data.hasMoreStories}
						<a href={resolve(`/?page=${data.storyPage + 1}`)} class="underline">Older stories</a>
					{/if}
				</nav>
			</div>
		{/if}
	</div>

	{#if isGenerating}
		<LoadingGame />
	{/if}
{/if}
