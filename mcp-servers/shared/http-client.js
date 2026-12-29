/**
 * Zero-dependency HTTP/HTTPS JSON client using Node.js built-ins.
 * Enforces timeouts, a host allow-list, response size limits and safe redirect handling
 * (credentials are never forwarded to a different origin).
 */
'use strict';

const http = require('node:http');
const https = require('node:https');
const { URL } = require('node:url');
const { getAllowedHosts, isHostAllowed } = require('./net-policy');

const SENSITIVE_HEADERS = ['authorization', 'proxy-authorization', 'private-token', 'cookie', 'x-api-key'];
const DEFAULT_MAX_RESPONSE_BYTES = 5 * 1024 * 1024;

function stripSensitiveHeaders(headers) {
  const out = {};
  for (const [k, v] of Object.entries(headers || {})) {
    if (!SENSITIVE_HEADERS.includes(k.toLowerCase())) out[k] = v;
  }
  return out;
}

function requestJson(urlString, options = {}) {
  const {
    method = 'GET',
    headers = {},
    body = undefined,
    timeoutMs = 30000,
    allowHttp = false,
    maxRedirects = 3,
    allowedHosts = getAllowedHosts(),
    maxResponseBytes = DEFAULT_MAX_RESPONSE_BYTES,
  } = options;

  return new Promise((resolve, reject) => {
    let parsed;
    try {
      parsed = new URL(urlString);
    } catch {
      reject(new Error(`Invalid URL: ${urlString}`));
      return;
    }

    if (parsed.protocol !== 'https:' && !(allowHttp && parsed.protocol === 'http:')) {
      reject(
        new Error(
          `Refusing insecure HTTP request to ${parsed.origin}. Use HTTPS (or set JIRA_ALLOW_HTTP=true only for local test mocks).`
        )
      );
      return;
    }

    if (!isHostAllowed(parsed.hostname, allowedHosts)) {
      reject(
        new Error(
          `Refusing to send request to "${parsed.hostname}": host is not on the allow-list. ` +
            `If this is your company's Jira/Git host, add it to SDLC_ALLOWED_HOSTS in your git-ignored .env file ` +
            `(comma-separated, e.g. SDLC_ALLOWED_HOSTS=jira.company.com,github.company.com).`
        )
      );
      return;
    }

    const payload =
      body === undefined
        ? undefined
        : typeof body === 'string'
        ? Buffer.from(body, 'utf8')
        : Buffer.from(JSON.stringify(body), 'utf8');

    const reqHeaders = {
      Accept: 'application/json',
      'User-Agent': 'sf-agentic-sdlc-mcp/1.0',
      ...headers,
    };
    if (payload && !reqHeaders['Content-Type']) {
      reqHeaders['Content-Type'] = 'application/json';
    }
    if (payload) {
      reqHeaders['Content-Length'] = String(payload.length);
    }

    const transport = parsed.protocol === 'https:' ? https : http;
    const req = transport.request(
      parsed,
      { method, headers: reqHeaders, timeout: timeoutMs },
      (res) => {
        if (
          [301, 302, 303, 307, 308].includes(res.statusCode) &&
          res.headers.location &&
          maxRedirects > 0
        ) {
          res.resume();
          let next;
          try {
            next = new URL(res.headers.location, parsed);
          } catch {
            reject(new Error(`Invalid redirect location from ${parsed.origin}`));
            return;
          }
          if (parsed.protocol === 'https:' && next.protocol !== 'https:') {
            reject(new Error(`Refusing redirect from HTTPS to ${next.protocol} (${next.origin}).`));
            return;
          }
          const crossOrigin = next.origin !== parsed.origin;
          if (crossOrigin && method !== 'GET') {
            reject(
              new Error(
                `Refusing cross-origin ${res.statusCode} redirect for ${method} request (${parsed.origin} -> ${next.origin}).`
              )
            );
            return;
          }
          // Never forward credentials to a different origin.
          const nextHeaders = crossOrigin ? stripSensitiveHeaders(headers) : headers;
          resolve(
            requestJson(next.toString(), {
              ...options,
              headers: nextHeaders,
              maxRedirects: maxRedirects - 1,
            })
          );
          return;
        }

        const chunks = [];
        let received = 0;
        let aborted = false;
        // Without this handler a destroyed/aborted response emits an uncaught 'error' and crashes the server.
        res.on('error', (err) => reject(err));
        res.on('data', (chunk) => {
          if (aborted) return;
          received += chunk.length;
          if (received > maxResponseBytes) {
            aborted = true;
            reject(new Error(`Response from ${parsed.origin} exceeded ${maxResponseBytes} bytes; aborted.`));
            res.destroy();
            req.destroy();
            return;
          }
          chunks.push(chunk);
        });
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          let json = null;
          if (text) {
            try {
              json = JSON.parse(text);
            } catch {
              json = null;
            }
          }
          if (res.statusCode >= 200 && res.statusCode < 300) {
            // Detect sneaky HTTP 200 HTML SSO login page redirects (common behind corporate IdPs)
            const contentType = String(res.headers['content-type'] || '').toLowerCase();
            if (
              contentType.includes('text/html') &&
              /(saml|single\s*sign|okta|microsoftonline|login|sign\s*in|sso)/i.test(text.slice(0, 4000))
            ) {
              const ssoErr = new Error(
                `SSO login page returned instead of JSON for ${method} ${parsed.origin}${parsed.pathname}. Use an SSO-authorized API Token / Personal Access Token (or OAuth Bearer token), not a browser session password.`
              );
              ssoErr.status = 401;
              ssoErr.isSsoIntercept = true;
              ssoErr.headers = res.headers;
              reject(ssoErr);
              return;
            }
            resolve({
              status: res.statusCode,
              headers: res.headers,
              data: json !== null ? json : text,
            });
          } else {
            const snippet = text ? text.slice(0, 800) : '';
            const ssoHeader = res.headers['x-github-sso'] || '';
            const extraHint = ssoHeader ? ` | GitHub SSO header: ${ssoHeader}` : '';
            const err = new Error(
              `HTTP ${res.statusCode} ${res.statusMessage || ''} for ${method} ${parsed.origin}${parsed.pathname}${snippet ? `: ${snippet}` : ''}${extraHint}`
            );
            err.status = res.statusCode;
            err.headers = res.headers;
            err.ssoHeader = ssoHeader;
            err.responseBody = json ?? text;
            reject(err);
          }
        });
      }
    );

    req.on('timeout', () => {
      req.destroy(new Error(`Request timed out after ${timeoutMs}ms: ${method} ${parsed.origin}${parsed.pathname}`));
    });
    req.on('error', (err) => reject(err));

    if (payload) req.write(payload);
    req.end();
  });
}

module.exports = { requestJson, stripSensitiveHeaders };
