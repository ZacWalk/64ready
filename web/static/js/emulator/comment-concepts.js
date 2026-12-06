//
// @fileoverview Teaching comments: the convention the site's programs follow,
// and what the editor makes of it
// @module emulator/comment-concepts
//
// Full-line comments (assembly `;`, BASIC `REM`) can teach:
//   == Title ==   starts a concept card
//   TRY: ...      something to change and run again
//   WATCH: ...    what to look at while it runs
//   NOTE: ...     a gotcha, a quirk, or the reason behind something
// The full-line comments that follow continue the card or callout until an
// empty comment, another heading or tag, or a line of code. An end-of-line
// comment may start with a tag too.
//
// classifyLines() says which part of a card each line is, so the editor can
// draw a card as one block; markComment() picks out the tags, addresses,
// mnemonics and keywords inside a comment, so prose and code read as one.
// Both only colour: the editor's overlay must keep every character exactly
// where the textarea underneath has it.
//

import { BASIC_KEYWORDS } from './basic-tokenizer.js';

export const CONCEPT_KINDS = ['heading', 'body', 'try', 'watch', 'note'];

// A heading has words between its == marks: a rule of = signs is not one.
const HEADING = /^\s*==(?=.*[^=\s])(.+?)==\s*$/;
const TAG = /^\s*(TRY|WATCH|NOTE):/i;

const MNEMONICS = new Set([
    'ADC', 'ASL', 'BCC', 'BCS', 'BEQ', 'BIT', 'BMI', 'BNE', 'BPL', 'BRK', 'BVC',
    'BVS', 'CLC', 'CLD', 'CLI', 'CLV', 'CMP', 'CPX', 'CPY', 'DEC', 'DEX', 'DEY',
    'EOR', 'INC', 'INX', 'INY', 'JMP', 'JSR', 'LDA', 'LDX', 'LDY', 'LSR', 'NOP',
    'ORA', 'PHA', 'PHP', 'PLA', 'PLP', 'ROL', 'ROR', 'RTI', 'RTS', 'SBC', 'SEC',
    'SED', 'SEI', 'STA', 'STX', 'STY', 'TAX', 'TAY', 'TSX', 'TXA', 'TXS', 'TYA'
]);
// Keywords that are also everyday English stay plain in prose.
const PROSE_WORDS = new Set(['AND', 'OR', 'NOT', 'TO', 'IF', 'ON', 'FOR', 'END', 'LET', 'GET', 'GO', 'FN', 'STOP', 'STEP', 'OPEN', 'CLOSE', 'WAIT', 'NEW', 'DEF', 'CONT']);
const BASIC_WORDS = new Set(BASIC_KEYWORDS.filter(word => /^[A-Z]{2,}\$?$/.test(word) && !PROSE_WORDS.has(word)));

//
// The text of a full-line comment, without its ; or line number and REM, or
// null when the line holds code.
//
export function commentText(line, language) {
    const match = language === 'asm'
        ? /^\s*;(.*)$/.exec(line)
        : /^\s*\d*\s*REM(.*)$/i.exec(line);
    return match ? match[1] : null;
}

//
// What a comment's text says it is: 'heading', 'try', 'watch', 'note',
// 'blank' (nothing but spaces) or null (plain prose).
//
export function conceptOf(text) {
    if (HEADING.test(text)) return 'heading';
    const tag = TAG.exec(text);
    if (tag) return tag[1].toLowerCase();
    return text.trim() === '' ? 'blank' : null;
}

//
// Each line's part in a card: { kind, first, last } or null. A card is a
// heading and the comments after it; a callout is a tagged comment and the
// comments after it, inside a card or on its own.
// @param {string[]} lines
// @param {string} language - 'asm' or 'basic'
//
export function classifyLines(lines, language) {
    const roles = new Array(lines.length).fill(null);
    let inCard = false;
    let current = null;
    for (let i = 0; i < lines.length; i++) {
        const text = commentText(lines[i], language);
        if (text === null) {
            inCard = false;
            current = null;
            continue;
        }
        const concept = conceptOf(text);
        if (concept === 'heading') {
            inCard = true;
            current = 'body';
            roles[i] = 'heading';
        } else if (concept === 'try' || concept === 'watch' || concept === 'note') {
            current = concept;
            roles[i] = concept;
        } else if (concept === 'blank') {
            current = inCard ? 'body' : null;
            roles[i] = current;
        } else {
            roles[i] = current;
        }
    }
    const group = kind => (kind === 'heading' || kind === 'body' ? 'card' : kind);
    return roles.map((kind, i) => kind && {
        kind,
        first: group(roles[i - 1] ?? null) !== group(kind) || kind === 'heading',
        last: group(roles[i + 1] ?? null) !== group(kind) || roles[i + 1] === 'heading'
    });
}

//
// The CSS classes for a line's part in a card, or ''.
//
export function lineClass(role) {
    if (!role) return '';
    return `cc-line cc-${role.kind}${role.first ? ' cc-first' : ''}${role.last ? ' cc-last' : ''}`;
}

// A number after these is a count, a factor or a line number, not an
// address: FOR D=1 TO 300, F/256, GOTO 900, "line 900".
const NOT_AN_ADDRESS_AFTER = /(?:\b(?:TO|STEP|GOTO|GOSUB|THEN|RUN|LIST)|[*/])\s*$/;
const LINE_WORD_AFTER = /\blines?\s*$/i;
const ADDRESS_AFTER = /(?:POKE|PEEK\(|SYS|WAIT)\s*$/;

//
// True when a decimal number in a comment reads as a memory address. In
// assembly an address is written in hex, so a decimal is a count, a year
// or a pitch. In BASIC addresses are decimal, and comments follow the rule
// for code: whatever POKE, PEEK, SYS or WAIT uses, and from 1024 (the
// screen) up otherwise. A year from the C64's time is not one: screen
// memory (to 2023) and the sprite pointers (2040-2047) lie just above.
// @param {number} value
// @param {string} language - 'asm' or 'basic'
// @param {string} [before] - The comment's text before the number
//
export function isCommentAddress(value, language, before = '') {
    if (language !== 'basic' || value < 256 || value > 0xFFFF) return false;
    if (ADDRESS_AFTER.test(before)) return true;
    return value >= 1024 && !(value >= 1970 && value <= 1999)
        && !NOT_AN_ADDRESS_AFTER.test(before) && !LINE_WORD_AFTER.test(before);
}

//
// Split a comment's text (it may start with its ;) into pieces to colour:
// [{ text, kind }] where kind is null, 'mark' (the == of a heading),
// 'title', 'tag-try', 'tag-watch', 'tag-note', 'addr' (a memory address the
// editor can explain), 'value' (an immediate #$xx) or 'code' (a mnemonic or
// BASIC keyword).
// @param {string} text
// @param {string} language - 'asm' or 'basic'
//
export function markComment(text, language) {
    const pieces = [];
    const push = (piece, kind = null) => {
        if (!piece) return;
        const last = pieces[pieces.length - 1];
        if (last && last.kind === null && kind === null) last.text += piece;
        else pieces.push({ text: piece, kind });
    };
    const lead = /^(\s*;?)/.exec(text)[1];
    push(lead);
    let rest = text.slice(lead.length);

    const heading = HEADING.exec(rest);
    if (heading) {
        const open = rest.indexOf('==');
        const close = rest.lastIndexOf('==');
        push(rest.slice(0, open));
        push('==', 'mark');
        push(rest.slice(open + 2, close), 'title');
        push('==', 'mark');
        push(rest.slice(close + 2));
        return pieces;
    }
    const tag = TAG.exec(rest);
    if (tag) {
        const end = tag[0].length;
        push(rest.slice(0, end - tag[1].length - 1));
        push(rest.slice(end - tag[1].length - 1, end), `tag-${tag[1].toLowerCase()}`);
        rest = rest.slice(end);
    }

    const words = language === 'asm' ? MNEMONICS : BASIC_WORDS;
    const pattern = /(#?\$[0-9A-Fa-f]{1,4}\b)|(\b\d{3,5}\b)|(\b[A-Z][A-Z0-9]*\$?)/g;
    let index = 0;
    for (const match of rest.matchAll(pattern)) {
        push(rest.slice(index, match.index));
        const [piece, hex, decimal, word] = match;
        if (hex) push(piece, piece.startsWith('#') ? 'value' : 'addr');
        else if (decimal) {
            const address = isCommentAddress(Number(decimal), language, rest.slice(0, match.index));
            push(piece, address ? 'addr' : null);
        }
        else push(piece, words.has(word) ? 'code' : null);
        index = match.index + piece.length;
    }
    push(rest.slice(index));
    return pieces;
}
