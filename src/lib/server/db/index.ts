import { FirestoreConnectionError } from './errors';
import { atomic, fail, numeric, type Row, type Store } from './store';
import { execute } from './operations';
export { FirestoreConnectionError };
export function throwFirestoreError(operation: string, cause: unknown): never {
	throw new FirestoreConnectionError('Firestore ' + operation + ' failed', cause);
}
export function getDatabaseErrorMessage(error: unknown) {
	return error instanceof FirestoreConnectionError
		? error.publicMessage
		: 'The database is temporarily unavailable. Please try again shortly.';
}
export function unwrapFirestore<T>(r: { data: T; error: unknown }): T {
	if (r.error) throwFirestoreError('query', r.error);
	return r.data;
}
async function result<T>(fn: (s: Store) => Promise<T>) {
	try {
		return { data: await atomic(fn), error: null };
	} catch (e) {
		return {
			data: null,
			error: {
				message: e instanceof Error ? e.message : 'DATABASE_ERROR',
				code: String((e as { code?: unknown })?.code ?? 'DATABASE_ERROR')
			}
		};
	}
}
class Documents {
	constructor(private name: string) {}
	private tests: ((row: Row) => boolean)[] = [];
	private ids?: unknown[];
	private equal?: [string, unknown];
	private sort: [string, number][] = [];
	private fields = '*';
	private start = 0;
	private end?: number;
	private action = 'read';
	private input: Row[] = [];
	private options: { onConflict?: string; ignoreDuplicates?: boolean } = {};
	select(fields = '*') {
		this.fields = fields;
		return this;
	}
	eq(k: string, v: unknown) {
		if (!this.equal || k === 'id') this.equal = [k, v];
		this.tests.push((r) => r[k] === v);
		return this;
	}
	neq(k: string, v: unknown) {
		this.tests.push((r) => r[k] !== v);
		return this;
	}
	is(k: string, v: unknown) {
		this.tests.push((r) => (r[k] ?? null) === v);
		return this;
	}
	not(k: string, op: string, v: unknown) {
		if (op !== 'is') fail('INVALID_FILTER');
		this.tests.push((r) => (r[k] ?? null) !== v);
		return this;
	}
	in(k: string, vs: unknown[]) {
		if (k === 'id') this.ids = vs;
		this.tests.push((r) => vs.includes(r[k]));
		return this;
	}
	gt(k: string, v: string | number) {
		this.tests.push((r) => r[k] != null && r[k] > v);
		return this;
	}
	gte(k: string, v: string | number) {
		this.tests.push((r) => r[k] != null && r[k] >= v);
		return this;
	}
	lt(k: string, v: string | number) {
		this.tests.push((r) => r[k] != null && r[k] < v);
		return this;
	}
	ilike(k: string, v: string) {
		this.tests.push((r) => String(r[k]).toLowerCase() === v.toLowerCase());
		return this;
	}
	or(expr: string) {
		if (expr === 'image_url.is.null,image_url.eq.') this.tests.push((r) => !r.image_url);
		else if (expr === 'image_object_name.not.is.null,and(image_url.not.is.null,image_url.neq.)')
			this.tests.push((r) => !!(r.image_object_name || r.image_url));
		else if (
			/^child_id\.(eq\.\d+,child_id\.is\.null|is\.null,child_id\.in\.\([\d,]*\))$/.test(expr)
		) {
			const ids = expr.match(/\d+/g)?.map(Number) ?? [];
			this.tests.push((r) => r.child_id == null || ids.includes(r.child_id));
		} else fail('INVALID_FILTER');
		return this;
	}
	order(k: string, opt = { ascending: true }) {
		this.sort.push([k, opt.ascending ? 1 : -1]);
		return this;
	}
	limit(n: number) {
		this.end = n;
		return this;
	}
	range(a: number, b: number) {
		this.start = a;
		this.end = b + 1;
		return this;
	}
	insert(data: Row | Row[]) {
		this.action = 'insert';
		this.input = Array.isArray(data) ? data : [data];
		return this;
	}
	upsert(data: Row | Row[], options: typeof this.options = {}) {
		this.insert(data);
		this.action = 'upsert';
		this.options = options;
		return this;
	}
	update(row: Row) {
		this.action = 'update';
		this.input = [row];
		return this;
	}
	delete() {
		this.action = 'delete';
		return this;
	}
	private async run(s: Store): Promise<Row[string][]> {
		const name = this.name;
		let rows: Row[] = [];
		if (['insert', 'upsert'].includes(this.action)) {
			const fields = this.options.onConflict?.split(',') ?? ['id'];
			const existing =
				fields[0] === 'id'
					? []
					: await s.rows(
							name,
							fields.length === 1 ? fields[0] : undefined,
							this.input[0]?.[fields[0]]
						);
			for (const data of this.input) {
				const old =
					fields[0] === 'id'
						? data.id != null
							? await s.one(name, data.id)
							: null
						: existing.find((r) => fields.every((f) => r[f] === data[f]));
				if (old && this.action === 'insert') fail('DUPLICATE');
				if (old && this.options.ignoreDuplicates) continue;
				const row = { ...old, ...data };
				if (!old && fields[0] !== 'id') {
					const lock = name + ':' + JSON.stringify(fields.map((f) => data[f]));
					await s.one('unique_keys', lock);
					s.put('unique_keys', { id: lock });
				}
				if (name === 'math_settings' && !(await s.one('child_profiles', data.child_id)))
					fail('CHILD_NOT_FOUND');
				if (
					row.id == null &&
					['child_profiles', 'lessons', 'math_settings', 'spelling_words', 'stories'].includes(name)
				) {
					row.id = numeric();
					if (await s.one(name, row.id)) fail('DUPLICATE');
				}
				rows.push(s.put(name, row));
			}
		} else {
			const [field, value] = this.equal ?? [];
			if (field === 'id') {
				const row = await s.one(name, value);
				if (row) rows = [row];
			} else if (this.ids) rows = await s.many(name, this.ids);
			else
				rows = await s.rows(
					name,
					field,
					value,
					!this.tests.length && !this.sort.length ? this.end : undefined
				);
			rows = rows
				.filter((r) => this.tests.every((test) => test(r)))
				.sort((a, b) => {
					for (const [k, dir] of this.sort) if (a[k] !== b[k]) return a[k] < b[k] ? -dir : dir;
					return 0;
				})
				.slice(this.start, this.end);
			if (this.action === 'update') rows = rows.map((r) => s.put(name, { ...r, ...this.input[0] }));
			if (this.action === 'delete')
				for (const row of rows) {
					s.remove(name, row.id);
					if (name === 'child_profiles') {
						for (const device of await s.rows('game_devices'))
							if (device.child_ids.includes(row.id))
								s.put('game_devices', { ...device, revoked_at: new Date().toISOString() });
						for (const table of [
							'math_settings',
							'math_attempts',
							'spelling_attempts',
							'game_sessions',
							'game_child_settings',
							'game_favorite_foods',
							'game_attempts',
							'game_reward_ledger',
							'game_generation_jobs',
							'app_story_jobs',
							'stories'
						])
							for (const item of await s.rows(table, 'child_id', row.id)) s.remove(table, item.id);
					}
				}
		}
		return this.fields === '*'
			? rows
			: rows.map(
					(r) =>
						Object.fromEntries(
							this.fields.split(',').map((k) => [k.trim(), r[k.trim()] ?? null])
						) as Row
				);
	}
	then<R>(
		resolve: (value: Awaited<ReturnType<typeof result<Row[string][]>>>) => R,
		reject?: (reason: unknown) => never
	) {
		return result((s) => this.run(s)).then(resolve, reject);
	}
	maybeSingle() {
		return result(async (s) => {
			const rows = await this.run(s);
			if (rows.length > 1) fail('MULTIPLE_ROWS');
			return rows[0] ?? null;
		});
	}
	single() {
		return result(async (s) => {
			const rows = await this.run(s);
			if (rows.length !== 1) fail('NOT_FOUND');
			return rows[0];
		});
	}
}
export async function getDatabase() {
	return {
		from: (name: string) => new Documents(name),
		rpc: (name: string, args: Row = {}) => result<Row[string]>((s) => execute(s, name, args))
	};
}
