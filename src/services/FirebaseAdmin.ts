import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';

let messaging: Messaging | undefined;

function normalizePrivateKey(value: string): string {
    let key = value.trim();
    if (
        (key.startsWith('"') && key.endsWith('"')) ||
        (key.startsWith("'") && key.endsWith("'"))
    ) {
        key = key.slice(1, -1);
    }

    return key
        .replace(/\r\n/g, '\n')
        .replace(/\\r\\n/g, '\n')
        .replace(/\\n/g, '\n')
        .replace(/\\+\n/g, '\n');
}

export function getFirebaseMessaging(): Messaging | null {
    const projectId = process.env.FIREBASE_PROJECT_ID;
    const clientEmail = process.env.FIREBASE_CLIENT_EMAIL;
    const rawPrivateKey = process.env.FIREBASE_PRIVATE_KEY;

    if (!projectId || !clientEmail || !rawPrivateKey) return null;
    if (messaging) return messaging;

    const privateKey = normalizePrivateKey(rawPrivateKey);
    if (
        !/-----BEGIN (?:RSA )?PRIVATE KEY-----/.test(privateKey) ||
        !/-----END (?:RSA )?PRIVATE KEY-----/.test(privateKey)
    ) {
        throw new Error('FIREBASE_PRIVATE_KEY must contain a complete PEM private key');
    }

    const app = getApps().find((existing) => existing.name === 'wedapola-fcm') ?? initializeApp({
        credential: cert({ projectId, clientEmail, privateKey }),
        projectId,
    }, 'wedapola-fcm');

    messaging = getMessaging(app);
    return messaging;
}
