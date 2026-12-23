// See https://svelte.dev/docs/kit/types#app.d.ts
// for information about these interfaces
declare global {
	namespace App {
		interface Error {
			message: string;
			code?: string;
			title?: string;
			retryable?: boolean;
			help?: string[];
		}
		interface Locals {
			requestId?: string;
			guest?: boolean;
			access?: import('#lib/server/games/authorization').AccessScope;
			user?: {
				isAdmin: boolean;
			};
		}
		// interface PageData {}
		// interface PageState {}
		// interface Platform {}
	}
}

export {};
