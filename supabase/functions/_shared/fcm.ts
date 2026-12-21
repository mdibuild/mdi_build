// Envoi de notifications push via l'API FCM v1, authentifié avec un compte
// de service Firebase (OAuth2 "JWT bearer flow"). Pas de dépendance npm —
// tout est signé/appelé avec les primitives Web Crypto disponibles dans
// l'environnement Deno des Edge Functions.

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

let cachedAccessToken: { token: string; expiresAt: number } | null = null;

function base64UrlEncode(bytes: Uint8Array | string): string {
  const raw = typeof bytes === 'string' ? bytes : String.fromCharCode(...bytes);
  return btoa(raw).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const base64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, '')
    .replace(/-----END PRIVATE KEY-----/, '')
    .replace(/\s/g, '');
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getAccessToken(serviceAccount: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);

  if (cachedAccessToken && cachedAccessToken.expiresAt > now + 60) {
    return cachedAccessToken.token;
  }

  const header = { alg: 'RS256', typ: 'JWT' };
  const claims = {
    iss: serviceAccount.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  };

  const encoder = new TextEncoder();
  const unsigned =
    base64UrlEncode(JSON.stringify(header)) +
    '.' +
    base64UrlEncode(JSON.stringify(claims));

  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(serviceAccount.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    encoder.encode(unsigned),
  );

  const jwt = `${unsigned}.${base64UrlEncode(new Uint8Array(signature))}`;

  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!response.ok) {
    throw new Error(`OAuth2 token exchange failed: ${await response.text()}`);
  }

  const json = await response.json();
  cachedAccessToken = {
    token: json.access_token,
    expiresAt: now + (json.expires_in ?? 3600),
  };
  return cachedAccessToken.token;
}

export interface PushMessage {
  title: string;
  body: string;
  data?: Record<string, unknown>;
}

/// Résultat d'un envoi. Seul 'invalid' autorise à supprimer le token : une
/// panne passagère ('failed') ne doit pas priver l'appareil de notifications.
export type SendResult = 'sent' | 'invalid' | 'failed';

// FCM limite la taille d'un message : un texte très long serait refusé.
const MAX_BODY_LENGTH = 1000;

// Canal Android créé par l'application (importance maximale).
const ANDROID_CHANNEL_ID = 'mdi_build_channel';

// Nouvelles tentatives en cas de panne passagère (surcharge, réseau).
const RETRY_DELAYS_MS = [500, 2000];

/// FCM n'accepte que des chaînes dans `data`.
function stringValues(data: Record<string, unknown>): Record<string, string> {
  const result: Record<string, string> = {};
  for (const [key, value] of Object.entries(data)) {
    if (value !== null && value !== undefined) {
      result[key] = String(value);
    }
  }
  return result;
}

export async function sendToToken(
  serviceAccount: ServiceAccount,
  token: string,
  message: PushMessage,
): Promise<SendResult> {
  const payload = JSON.stringify({
    message: {
      token,
      notification: {
        title: message.title,
        body: message.body.slice(0, MAX_BODY_LENGTH),
      },
      data: stringValues(message.data ?? {}),
      // Priorité haute : le téléphone en veille est réveillé tout de suite.
      android: {
        priority: 'HIGH',
        notification: {
          channel_id: ANDROID_CHANNEL_ID,
          notification_priority: 'PRIORITY_MAX',
          default_sound: true,
          visibility: 'PUBLIC',
        },
      },
      apns: {
        headers: { 'apns-priority': '10' },
        payload: { aps: { sound: 'default' } },
      },
      webpush: {
        headers: { Urgency: 'high' },
        notification: { icon: '/icons/Icon-192.png' },
      },
    },
  });

  for (let attempt = 0; ; attempt++) {
    let status = 0;
    let text = '';
    try {
      const accessToken = await getAccessToken(serviceAccount);
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${serviceAccount.project_id}/messages:send`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
          },
          body: payload,
        },
      );
      if (response.ok) {
        await response.body?.cancel();
        return 'sent';
      }
      status = response.status;
      text = await response.text();
    } catch (error) {
      text = String(error);
    }

    // Token périmé (appli désinstallée, jeton renouvelé) : définitif.
    if (status === 404 || text.includes('UNREGISTERED')) {
      return 'invalid';
    }

    const transient = status === 0 || status === 429 || status >= 500;
    if (!transient || attempt >= RETRY_DELAYS_MS.length) {
      console.error(`FCM send failed (${status}): ${text}`);
      return 'failed';
    }
    await new Promise((resolve) =>
      setTimeout(resolve, RETRY_DELAYS_MS[attempt])
    );
  }
}

export function loadServiceAccount(): ServiceAccount {
  const raw = Deno.env.get('FIREBASE_SERVICE_ACCOUNT');
  if (!raw) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT secret is not set.');
  }
  return JSON.parse(raw);
}
