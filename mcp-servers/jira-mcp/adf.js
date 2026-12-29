/**
 * Jira REST API helpers: supports Jira Cloud (API v3 + ADF) and
 * Jira Server / Data Center (API v2 + plain text / wiki markup).
 */
'use strict';

function adfToText(node) {
  if (node === null || node === undefined) return '';
  if (typeof node === 'string') return node;
  if (typeof node !== 'object') return String(node);

  if (node.type === 'text') return node.text || '';
  if (node.type === 'hardBreak') return '\n';
  if (node.type === 'mention') return `@${node.attrs?.text || node.attrs?.id || 'user'}`;
  if (node.type === 'emoji') return node.attrs?.shortName || '';
  if (node.type === 'inlineCard') return node.attrs?.url || '';

  const children = Array.isArray(node.content)
    ? node.content.map(adfToText)
    : [];

  switch (node.type) {
    case 'doc':
      return children.join('\n\n').trim();
    case 'paragraph':
      return children.join('');
    case 'heading': {
      const level = node.attrs?.level || 2;
      return `${'#'.repeat(level)} ${children.join('')}`;
    }
    case 'bulletList':
      return children.map((c) => `- ${c}`).join('\n');
    case 'orderedList':
      return children.map((c, idx) => `${idx + 1}. ${c}`).join('\n');
    case 'listItem':
      return children.join('\n  ');
    case 'codeBlock': {
      const lang = node.attrs?.language || '';
      return `\`\`\`${lang}\n${children.join('')}\n\`\`\``;
    }
    case 'blockquote':
      return children.map((c) => `> ${c}`).join('\n');
    case 'table':
      return children.join('\n');
    case 'tableRow':
      return `| ${children.join(' | ')} |`;
    case 'tableCell':
    case 'tableHeader':
      return children.join(' ').replace(/\n+/g, ' ');
    case 'rule':
      return '---';
    default:
      return children.join('');
  }
}

function textToAdf(text) {
  const safe = String(text ?? '');
  const lines = safe.split(/\r?\n/);
  const content = [];
  let inCode = false;
  let codeLang = '';
  let codeLines = [];

  const flushParagraph = (line) => {
    if (!line.trim()) return;
    if (/^###\s+/.test(line)) {
      content.push({
        type: 'heading',
        attrs: { level: 3 },
        content: [{ type: 'text', text: line.replace(/^###\s+/, '') }],
      });
    } else if (/^##\s+/.test(line)) {
      content.push({
        type: 'heading',
        attrs: { level: 2 },
        content: [{ type: 'text', text: line.replace(/^##\s+/, '') }],
      });
    } else if (/^#\s+/.test(line)) {
      content.push({
        type: 'heading',
        attrs: { level: 1 },
        content: [{ type: 'text', text: line.replace(/^#\s+/, '') }],
      });
    } else {
      content.push({
        type: 'paragraph',
        content: [{ type: 'text', text: line }],
      });
    }
  };

  for (const line of lines) {
    if (line.trim().startsWith('```')) {
      if (!inCode) {
        inCode = true;
        codeLang = line.trim().slice(3).trim();
        codeLines = [];
      } else {
        content.push({
          type: 'codeBlock',
          attrs: codeLang ? { language: codeLang } : {},
          content: [{ type: 'text', text: codeLines.join('\n') }],
        });
        inCode = false;
        codeLang = '';
        codeLines = [];
      }
      continue;
    }
    if (inCode) {
      codeLines.push(line);
    } else {
      flushParagraph(line);
    }
  }

  if (inCode && codeLines.length) {
    content.push({
      type: 'codeBlock',
      attrs: codeLang ? { language: codeLang } : {},
      content: [{ type: 'text', text: codeLines.join('\n') }],
    });
  }

  if (!content.length) {
    content.push({
      type: 'paragraph',
      content: [{ type: 'text', text: safe || ' ' }],
    });
  }

  return { type: 'doc', version: 1, content };
}

function extractAcceptanceCriteria(descriptionText, fields, configuredFields = []) {
  const found = [];

  for (const key of configuredFields) {
    if (key in (fields || {}) && fields[key] !== null && fields[key] !== undefined) {
      const val = fields[key];
      const text = typeof val === 'object' ? adfToText(val) : String(val);
      if (text.trim()) found.push({ source: key, text: text.trim() });
    }
  }

  if (found.length) return found;

  // Fallback: parse "Acceptance Criteria" section from description text
  if (descriptionText) {
    const match = descriptionText.match(
      /(?:^|\n)(?:#+\s*)?acceptance\s+criteria\s*:?\s*\n([\s\S]*?)(?:\n(?:#+\s*|\*\*[A-Z][^*]+\*\*:?\s*\n)|$)/i
    );
    if (match && match[1].trim()) {
      found.push({ source: 'description', text: match[1].trim() });
    }
  }
  return found;
}

module.exports = { adfToText, textToAdf, extractAcceptanceCriteria };
