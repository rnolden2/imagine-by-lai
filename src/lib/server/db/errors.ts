export class FirestoreConnectionError extends Error {
	status = 503;
	publicMessage: string;

	constructor(message: string, cause?: unknown) {
		super(message);
		this.name = 'FirestoreConnectionError';
		this.cause = cause;
		this.publicMessage = 'The database is temporarily unavailable. Please try again shortly.';
	}
}
