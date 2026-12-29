/**
 * Minimal, zero-dependency MCP stdio JSON-RPC 2.0 server runtime.
 * Follows MCP stdio transport specification: newline-delimited JSON messages
 * on stdin/stdout, diagnostic logging strictly on stderr.
 *
 * Adds: secret redaction, append-only JSONL audit log of every tool call, and
 * tool annotations (readOnlyHint / destructiveHint) so MCP clients can ask the human
 * to confirm risky tools instead of auto-approving them.
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');
const readline = require('node:readline');

const SUPPORTED_PROTOCOL_VERSIONS = [
  '2025-06-18',
  '2025-03-26',
  '2024-11-05',
];

// Env var NAMES that hold secrets. "PAT" only counts as a whole word (so PATH / PATHEXT are NOT matched).
const SECRET_ENV_NAME = /TOKEN|PASSWORD|PASSWD|SECRET|API_?KEY|CREDENTIAL|(^|_)PAT($|_)/i;

// Well-known credential shapes, redacted even if they never appeared in the environment.
const SECRET_VALUE_PATTERNS = [
  /\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b/g,
  /\bgithub_pat_[A-Za-z0-9_]{20,}\b/g,
  /\bglpat-[A-Za-z0-9_-]{16,}\b/g,
  /\bATATT[A-Za-z0-9_\-=]{20,}/g,
  /\bAKIA[0-9A-Z]{16}\b/g,
  /\bxox[baprs]-[A-Za-z0-9-]{10,}\b/g,
  /-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----[\s\S]*?(?:-----END (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----|$)/g,
];

function redactSecrets(text, extraSecrets = []) {
  if (typeof text !== 'string') return String(text ?? '');
  let out = text;
  const envSecretKeys = Object.keys(process.env).filter((k) => SECRET_ENV_NAME.test(k));
  const values = [
    ...extraSecrets,
    ...envSecretKeys.map((k) => process.env[k]),
  ].filter((v) => v && String(v).length >= 8);

  for (const val of values) {
    out = out.split(String(val)).join('***REDACTED***');
  }
  for (const re of SECRET_VALUE_PATTERNS) {
    out = out.replace(re, '***REDACTED***');
  }
  // Redact common Authorization / token URL patterns
  out = out.replace(/(Bearer|Basic)\s+[A-Za-z0-9._~+/=-]+/gi, '$1 ***REDACTED***');
  out = out.replace(/(https?:\/\/)([^:@/\s]+):([^@/\s]+)@/gi, '$1***:***@');
  return out;
}

function summarizeArgs(args) {
  const summary = {};
  for (const [k, v] of Object.entries(args || {})) {
    if (typeof v === 'string') {
      const clean = redactSecrets(v);
      summary[k] = clean.length > 200 ? `${clean.slice(0, 200)}...(${clean.length} chars)` : clean;
    } else if (Array.isArray(v)) {
      summary[k] = `[array:${v.length}]`;
    } else if (v && typeof v === 'object') {
      summary[k] = `{keys:${Object.keys(v).join(',')}}`;
    } else {
      summary[k] = v;
    }
  }
  return summary;
}

class McpServer {
  constructor({ name, version, description = '', auditLogPath = '' }) {
    this.name = name;
    this.version = version;
    this.description = description;
    this.auditLogPath = auditLogPath;
    this.tools = new Map();
    this.initialized = false;
  }

  registerTool(definition, handler) {
    if (!definition || !definition.name || !definition.inputSchema) {
      throw new Error(`Invalid tool definition: ${JSON.stringify(definition)}`);
    }
    this.tools.set(definition.name, { definition, handler });
  }

  /** Attach MCP tool annotations: { toolName: { readOnlyHint, destructiveHint, openWorldHint, idempotentHint } } */
  setAnnotations(map) {
    for (const [toolName, annotations] of Object.entries(map)) {
      const entry = this.tools.get(toolName);
      if (!entry) throw new Error(`setAnnotations: unknown tool ${toolName}`);
      entry.definition.annotations = { ...(entry.definition.annotations || {}), ...annotations };
    }
  }

  log(level, message) {
    const safe = redactSecrets(message);
    process.stderr.write(`[${this.name}] [${level}] ${safe}\n`);
  }

  audit(event) {
    if (!this.auditLogPath) return;
    try {
      fs.mkdirSync(path.dirname(this.auditLogPath), { recursive: true });
      const record = {
        ts: new Date().toISOString(),
        server: this.name,
        osUser: process.env.USERNAME || process.env.USER || '',
        ...event,
      };
      fs.appendFileSync(this.auditLogPath, `${JSON.stringify(record)}\n`, { encoding: 'utf8' });
    } catch (err) {
      this.log('warn', `Audit log write failed: ${err?.message || err}`);
    }
  }

  send(payload) {
    process.stdout.write(`${JSON.stringify(payload)}\n`);
  }

  sendResult(id, result) {
    this.send({ jsonrpc: '2.0', id, result });
  }

  sendError(id, code, message, data) {
    const err = { code, message: redactSecrets(message) };
    if (data !== undefined) err.data = data;
    this.send({ jsonrpc: '2.0', id, error: err });
  }

  async handleMessage(msg) {
    if (!msg || msg.jsonrpc !== '2.0') {
      if (msg && msg.id !== undefined) {
        this.sendError(msg.id, -32600, 'Invalid JSON-RPC 2.0 request');
      }
      return;
    }

    const { id, method, params } = msg;
    const isNotification = id === undefined || id === null;

    try {
      switch (method) {
        case 'initialize': {
          const requestedVersion = params?.protocolVersion;
          const protocolVersion = SUPPORTED_PROTOCOL_VERSIONS.includes(requestedVersion)
            ? requestedVersion
            : SUPPORTED_PROTOCOL_VERSIONS[SUPPORTED_PROTOCOL_VERSIONS.length - 1];
          this.sendResult(id, {
            protocolVersion,
            capabilities: {
              tools: { listChanged: false },
            },
            serverInfo: {
              name: this.name,
              version: this.version,
            },
          });
          return;
        }
        case 'notifications/initialized': {
          this.initialized = true;
          return;
        }
        case 'notifications/cancelled': {
          return;
        }
        case 'ping': {
          if (!isNotification) this.sendResult(id, {});
          return;
        }
        case 'tools/list': {
          const tools = Array.from(this.tools.values()).map((t) => t.definition);
          this.sendResult(id, { tools });
          return;
        }
        case 'tools/call': {
          const toolName = params?.name;
          const args = params?.arguments || {};
          const entry = this.tools.get(toolName);
          if (!entry) {
            this.sendError(id, -32602, `Unknown tool: ${toolName}`);
            return;
          }
          const started = Date.now();
          try {
            const output = await entry.handler(args);
            const text =
              typeof output === 'string'
                ? output
                : JSON.stringify(output, null, 2);
            this.audit({
              tool: toolName,
              args: summarizeArgs(args),
              outcome: 'ok',
              ms: Date.now() - started,
            });
            this.sendResult(id, {
              content: [{ type: 'text', text: redactSecrets(text) }],
              isError: false,
            });
          } catch (toolErr) {
            const message = redactSecrets(toolErr?.message || String(toolErr));
            this.audit({
              tool: toolName,
              args: summarizeArgs(args),
              outcome: 'error',
              error: message.slice(0, 300),
              ms: Date.now() - started,
            });
            this.log('error', `Tool ${toolName} failed: ${message}`);
            this.sendResult(id, {
              content: [{ type: 'text', text: `ERROR: ${message}` }],
              isError: true,
            });
          }
          return;
        }
        default: {
          if (!isNotification) {
            this.sendError(id, -32601, `Method not found: ${method}`);
          }
          return;
        }
      }
    } catch (err) {
      this.log('error', `Unhandled error in ${method}: ${err?.stack || err}`);
      if (!isNotification) {
        this.sendError(id, -32603, err?.message || 'Internal server error');
      }
    }
  }

  start() {
    this.log('info', `Starting ${this.name} v${this.version} (stdio)`);
    const rl = readline.createInterface({
      input: process.stdin,
      crlfDelay: Infinity,
    });

    rl.on('line', (line) => {
      const trimmed = line.trim();
      if (!trimmed) return;
      let parsed;
      try {
        parsed = JSON.parse(trimmed);
      } catch (e) {
        this.sendError(null, -32700, `Parse error: ${e.message}`);
        return;
      }
      Promise.resolve(this.handleMessage(parsed)).catch((err) => {
        this.log('error', `Async dispatch error: ${err?.message || err}`);
      });
    });

    rl.on('close', () => {
      this.log('info', 'stdin closed, shutting down.');
      process.exit(0);
    });

    process.on('SIGINT', () => process.exit(0));
    process.on('SIGTERM', () => process.exit(0));
  }
}

module.exports = { McpServer, redactSecrets, summarizeArgs };
