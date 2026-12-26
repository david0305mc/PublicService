import {createRemoteJWKSet, decodeJwt, jwtVerify} from 'jose';

export class ApiError extends Error {
  constructor(status, code) { super(code); this.status = status; this.code = code; }
}
const providers = {
  google: {
    issuers: ['https://accounts.google.com', 'accounts.google.com'],
    keys: createRemoteJWKSet(new URL('https://www.googleapis.com/oauth2/v3/certs')),
    setting: 'GOOGLE_CLIENT_IDS',
  },
  apple: {
    issuers: ['https://appleid.apple.com'],
    keys: createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys')),
    setting: 'APPLE_CLIENT_IDS',
  },
};
export const values = value => typeof value === 'string' ? value.split(',').map(v => v.trim()).filter(Boolean) : [];
export function authConfig(env) {
  return Object.fromEntries(Object.entries(providers).map(([name, p]) => [name, {enabled: values(env[p.setting]).length > 0}]));
}
export async function sha256(value) {
  return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))), b => b.toString(16).padStart(2, '0')).join('');
}
// Key resolvers can be replaced by real signed local keys in tests. Production
// always uses the fixed Google/Apple JWKS URLs; no token-controlled key URLs.
export function createAuthenticator(keyResolvers = {}) {
  return async (request, env) => {
    const header = request.headers.get('authorization') || '';
    if (!header) throw new ApiError(401, 'LOGIN_REQUIRED');
    if (header.length > 16384 || !/^Bearer [A-Za-z0-9_.-]+$/.test(header)) throw new ApiError(401, 'INVALID_TOKEN');
    if (!Object.values(authConfig(env)).some(p => p.enabled)) throw new ApiError(503, 'AUTH_NOT_CONFIGURED');
    const token = header.slice(7);
    let untrusted;
    try { untrusted = decodeJwt(token); } catch { throw new ApiError(401, 'INVALID_TOKEN'); }
    const entry = Object.entries(providers).find(([, p]) => p.issuers.includes(untrusted.iss));
    if (!entry) throw new ApiError(401, 'INVALID_TOKEN');
    const [provider, config] = entry;
    const audience = values(env[config.setting]);
    if (!audience.length) throw new ApiError(503, 'PROVIDER_NOT_CONFIGURED');
    let payload;
    try {
      ({payload} = await jwtVerify(token, keyResolvers[provider] || config.keys, {
        algorithms: ['RS256'], issuer: config.issuers, audience,
        requiredClaims: ['iss', 'aud', 'sub', 'exp', 'iat'], maxTokenAge: '2h', clockTolerance: 5,
      }));
    } catch { throw new ApiError(401, 'INVALID_TOKEN'); }
    if (typeof payload.sub !== 'string' || !payload.sub || payload.sub.length > 255 ||
        (payload.azp != null && (typeof payload.azp !== 'string' || !audience.includes(payload.azp)))) throw new ApiError(401, 'INVALID_TOKEN');
    // Email never links accounts: Google and Apple remain distinct identities.
    return {id: await sha256(`${provider}\0${payload.sub}`), provider, subject: payload.sub};
  };
}
export const authenticate = createAuthenticator();
