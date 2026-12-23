import { beforeEach, expect, it, vi } from 'vitest';
import { error, type RequestEvent } from '@sveltejs/kit';
const mocks = vi.hoisted(() => ({
	access: vi.fn(),
	child: vi.fn(),
	enqueue: vi.fn(),
	recover: vi.fn(),
	authorize: vi.fn(),
	cancel: vi.fn(),
	imageObject: vi.fn()
}));
vi.mock('./games/authorization', () => ({ access: mocks.access, requireChild: mocks.child }));
vi.mock('./image-storage', () => ({ assertStoryImageObject: mocks.imageObject }));
vi.mock('./story-jobs', () => ({
	enqueueStoryJob: mocks.enqueue,
	recoverStoryJob: mocks.recover,
	authorizeStoryJob: mocks.authorize,
	cancelStoryJob: mocks.cancel,
	storyJobFailure: () => null
}));
import {
	createMobileStory,
	createMobileStoryImage,
	recoverMobileStory,
	getMobileStoryJob,
	cancelMobileStoryJob
} from './mobile-story-requests';
const id = 'b02e6b2b-46dc-4123-b4f6-294bd5948ae1';
const body = {
	key: id,
	actor: 'parent',
	childId: 2,
	prompt: 'A kind dragon learns to share',
	themes: null
};
const job = {
	id,
	status: 'queued',
	stage: 'text',
	result_story_id: null,
	input: { secret: 'private' },
	lease_token: 123
};
function event(method = 'POST', data: unknown = body, origin = 'https://app.example') {
	const url = new URL(`https://app.example/api/mobile/story-requests?key=${id}&actor=parent`);
	return {
		url,
		params: { jobId: id },
		locals: { user: { isAdmin: true } },
		request: new Request(url, {
			method,
			headers: { origin, 'content-type': 'application/json' },
			...(method === 'POST' ? { body: JSON.stringify(data) } : {})
		})
	} as unknown as RequestEvent;
}
beforeEach(() => {
	vi.clearAllMocks();
	mocks.access.mockResolvedValue({ parent: true, deviceId: null, childIds: [2] });
	mocks.child.mockResolvedValue(undefined);
	mocks.enqueue.mockResolvedValue(job);
	mocks.authorize.mockResolvedValue(job);
	mocks.recover.mockResolvedValue(id);
});
it('preserves the idempotency key and returns only public job status', async () => {
	const result = await createMobileStory(event());
	expect(mocks.enqueue).toHaveBeenCalledWith(expect.anything(), {
		key: id,
		kind: 'create',
		childId: 2,
		input: { prompt: body.prompt, themes: null }
	});
	expect(result).toEqual({
		job: { id, status: 'queued', stage: 'text', storyId: null, errorCode: null }
	});
});
it('blocks actor changes, unauthorized children, and malformed requests before enqueue', async () => {
	mocks.access.mockResolvedValueOnce({ parent: false, deviceId: id, childIds: [2] });
	await expect(createMobileStory(event())).rejects.toMatchObject({ status: 409 });
	mocks.child.mockImplementationOnce(() => error(404, 'Child not found'));
	await expect(createMobileStory(event())).rejects.toMatchObject({ status: 404 });
	await expect(
		createMobileStory(event('POST', { ...body, prompt: 'short' }))
	).rejects.toMatchObject({ status: 400 });
	await expect(
		createMobileStory(event('POST', body, 'https://evil.example'))
	).rejects.toMatchObject({ status: 403 });
	expect(mocks.enqueue).not.toHaveBeenCalled();
});
it('recovers accepted jobs without enqueuing or exposing worker state', async () => {
	expect(await recoverMobileStory(event('GET'))).toEqual({
		job: { id, status: 'queued', stage: 'text', storyId: null, errorCode: null }
	});
	mocks.recover.mockResolvedValueOnce(null);
	expect(await recoverMobileStory(event('GET'))).toEqual({ job: null });
	expect(mocks.enqueue).not.toHaveBeenCalled();
});
it('delegates inspection and cancellation to the existing job authorization', async () => {
	const e = event('DELETE');
	await cancelMobileStoryJob(e);
	expect(mocks.cancel).toHaveBeenCalledWith(e, id);
	expect(mocks.authorize).toHaveBeenCalledWith(e, id);
	mocks.authorize.mockImplementationOnce(() => error(404, 'Job not found'));
	await expect(getMobileStoryJob(event('GET'))).rejects.toMatchObject({ status: 404 });
});

it('image regeneration requires parent access and preserves the target and key', async () => {
	const e = event('POST', {
		...body,
		childId: 0,
		prompt: '',
		kind: 'regenerate_image',
		storyId: 9
	});
	e.locals.user = { isAdmin: false };
	await expect(createMobileStoryImage(e)).rejects.toMatchObject({ status: 403 });
	expect(mocks.enqueue).not.toHaveBeenCalled();
	e.locals.user = { isAdmin: true };
	await createMobileStoryImage(e);
	expect(mocks.enqueue).toHaveBeenCalledWith(e, {
		key: id,
		kind: 'regenerate_image',
		storyId: 9,
		input: {}
	});
});
it('stories from images validate the object and send only the selected source and prompt', async () => {
	const e = event('POST', {
		...body,
		childId: 0,
		kind: 'from_image',
		sourceObject: 'story/source.png'
	});
	e.locals.user = { isAdmin: true };
	await createMobileStoryImage(e);
	expect(mocks.imageObject).toHaveBeenCalledWith('story/source.png');
	expect(mocks.enqueue).toHaveBeenCalledWith(e, {
		key: id,
		kind: 'from_image',
		input: { prompt: body.prompt, source_object: 'story/source.png' }
	});
});
