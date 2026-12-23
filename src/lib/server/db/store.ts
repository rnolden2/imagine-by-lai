import {
	Firestore,
	type Transaction,
	type DocumentData,
	type Query
} from '@google-cloud/firestore';
import { randomUUID, createHash, randomInt } from 'node:crypto';
export type Row = DocumentData;
export const key = (...values: unknown[]) =>
	createHash('sha256').update(JSON.stringify(values)).digest('hex');
export const now = () => new Date().toISOString();
export const later = (seconds: number) => new Date(Date.now() + seconds * 1000).toISOString();
export const numeric = () => randomInt(1, 2147483647);
export function fail(code: string): never {
	throw new Error(code);
}
let client: Firestore;
export function database() {
	const emulated = process.env.FIRESTORE_EMULATOR_HOST;
	if (process.env.NODE_ENV === 'test' && !emulated) fail('Firestore tests require an emulator');
	return (client ??= new Firestore({
		projectId: emulated ? 'demo-imagine' : 'api-project-371618',
		databaseId: 'hazel',
		ignoreUndefinedProperties: true
	}));
}
export const collection = (name: string) =>
	database()
		.collection('imagine_by_lai')
		.doc(process.env.FIRESTORE_EMULATOR_HOST ? process.env.IMAGINE_TEST_NAMESPACE || 'v1' : 'v1')
		.collection(name);
// Encode structured payloads so nested arrays and arbitrary map keys round-trip.
function encode(row: Row) {
	return Object.fromEntries(
		Object.entries(row).map(([k, v]) => [
			k,
			v && typeof v === 'object' ? { json: JSON.stringify(v) } : v
		])
	);
}
function decode(row: Row) {
	return Object.fromEntries(
		Object.entries(row).map(([k, v]) => [
			k,
			v && typeof v === 'object' && typeof v.json === 'string' ? JSON.parse(v.json) : v
		])
	) as Row;
}
export class Store {
	private tx: Transaction;
	constructor(tx: Transaction) {
		this.tx = tx;
	}
	private writes = new Map<string, Row | null>();
	async rows(name: string, field?: string, value?: unknown, limit?: number) {
		let q: Query = collection(name);
		if (field) q = q.where(field, '==', value);
		if (limit) q = q.limit(limit);
		return (await this.tx.get(q)).docs.map((d) => decode(d.data()));
	}
	async many(name: string, ids: unknown[]) {
		if (!ids.length) return [];
		const docs = await this.tx.getAll(
			...[...new Set(ids)].map((id) => collection(name).doc(key(id)))
		);
		return docs.flatMap((d) => (d.exists ? [decode(d.data()!)] : []));
	}
	async one(name: string, id: unknown) {
		const ref = collection(name).doc(key(id));
		if (this.writes.has(ref.path)) return this.writes.get(ref.path) ?? null;
		const data = (await this.tx.get(ref)).data();
		return data ? decode(data) : null;
	}
	put(name: string, data: Row): Row {
		const row: Row = { id: randomUUID(), created_at: now(), ...data, updated_at: now() };
		this.writes.set(collection(name).doc(key(row.id)).path, row);
		return row;
	}
	remove(name: string, id: unknown) {
		this.writes.set(collection(name).doc(key(id)).path, null);
	}
	flush() {
		for (const [path, row] of this.writes) {
			const ref = database().doc(path);
			if (row) this.tx.set(ref, encode(row));
			else this.tx.delete(ref);
		}
	}
}
export function atomic<T>(work: (store: Store) => Promise<T>) {
	return database().runTransaction(async (tx) => {
		const s = new Store(tx);
		const result = await work(s);
		s.flush();
		return result;
	});
}
