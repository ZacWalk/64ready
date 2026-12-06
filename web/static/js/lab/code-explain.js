//
// @fileoverview What the thing under the caret or pointer means: the one
// line of help the editor shows under the code
// @module lab/code-explain
//
// It knows 6502 mnemonics and the assembler's directives, BASIC keywords
// and variables, {CLR}-style control codes, numbers as values, memory
// addresses (from the memory map, loaded on first use) and the teaching
// tags of comment-concepts.js. A number is looked up as an address only
// where it is one: not after # (an immediate value), and in BASIC only when
// it follows POKE, PEEK(, SYS or WAIT, or is 1024 or more and not a line
// number.
//

import { MNEMONIC_HELP, BASIC_HELP, explainControlCode, loadAddressHelp } from './code-help.js';
import { isCommentAddress } from '../emulator/comment-concepts.js';

const DIRECTIVE_HELP = {
    ORG: 'Sets the address the code that follows is assembled at. *= does the same.',
    BYTE: 'Puts the bytes listed into the program, as data. Also .BYTE or !byte.',
    WORD: 'Puts 16-bit values into the program, low byte first, as the 6502 reads them.',
    TEXT: 'Puts the characters of a string into the program as PETSCII.',
    ASCIIZ: 'Puts a string into the program with a zero byte after it, to mark its end.',
    EQU: 'Gives a name to a value: NAME = value does the same.'
};

const TAG_HELP = {
    TRY: 'Something to change: edit the line it points at, then press Run to see the difference.',
    WATCH: 'Where to look while it runs: the screen, the monitor\'s registers and memory, or Inside the program.',
    NOTE: 'A quirk of the C64, or the reason behind the code next to it.'
};

const REGISTER_HELP = {
    A: 'The accumulator: arithmetic and logic happen here.',
    X: 'The X index register: a counter, or an offset added to an address.',
    Y: 'The Y index register: a counter, or an offset added to an address.'
};

const PIECE = /\{[^}]*\}|(?:TRY|WATCH|NOTE):|#?\$[0-9A-Fa-f]{1,4}|#?%[01]{1,8}|#?\d+(?:\.\d+)?|[A-Za-z][A-Za-z0-9]*[$%]?\(?/g;

const hex = (value, digits) => '$' + value.toString(16).toUpperCase().padStart(digits, '0');

// Where a comment starts on a line, or -1: an assembly ;, or BASIC's REM
// (outside quotes in both).
function commentStart(line, language) {
    let quoted = false;
    for (let i = 0; i < line.length; i++) {
        if (line[i] === '"') quoted = !quoted;
        else if (!quoted && language === 'asm' && line[i] === ';') return i;
        else if (!quoted && language === 'basic' && /^REM/i.test(line.slice(i, i + 3))) return i + 3;
    }
    return -1;
}

function insideQuotes(line, column) {
    let quoted = false;
    for (let i = 0; i < column && i < line.length; i++) if (line[i] === '"') quoted = !quoted;
    return quoted;
}

const SORTED_BASIC_KEYS = Object.keys(BASIC_HELP)
    .filter(key => /[A-Z]/.test(key[0]))
    .sort((a, b) => b.length - a.length);

//
// The BASIC keyword that covers `column`, reading keywords from `start` as
// the C64 does: they need no spaces between them (PRINTCHR$(65)).
//
function basicKeywordAt(line, start, column) {
    const upper = line.toUpperCase();
    let i = start;
    while (i <= column) {
        let keyword = null;
        for (let k = 0; k < SORTED_BASIC_KEYS.length; k++) {
            const candidate = SORTED_BASIC_KEYS[k];
            if (upper.startsWith(candidate, i)) {
                keyword = candidate;
                break;
            }
        }
        if (!keyword) return null;
        if (column < i + keyword.length) return keyword;
        i += keyword.length;
    }
    return null;
}

function describeValue(value) {
    return `${value} = ${hex(value, value > 0xFF ? 4 : 2)}` +
        (value <= 0xFF ? ` = %${value.toString(2).padStart(8, '0')}` : '');
}

//
// @param {Object} options
// @param {string} [options.addressHelpUrl] - address-help.json
// @param {Function} [options.onReady] - Called once addresses can be explained
//
export function createExplainer({ addressHelpUrl = null, onReady = () => {} } = {}) {
    let lookup = null;
    let loading = null;

    function loadAddresses() {
        if (loading || !addressHelpUrl) return;
        loading = loadAddressHelp(addressHelpUrl)
            .then(result => {
                lookup = result;
                onReady();
            })
            .catch(error => console.warn('Address help is unavailable:', error));
    }

    function explainAddress(value, written) {
        loadAddresses();
        const entry = lookup?.lookup(value);
        const where = written.startsWith('$') ? `${written} = ${value}` : `${written} = ${hex(value, 4)}`;
        if (!entry) return lookup ? { term: written, text: `Address ${where}.` } : null;
        const name = entry.label ? `${entry.label}: ` : '';
        const range = entry.end > entry.start ? `, in ${hex(entry.start, 4)}-${hex(entry.end, 4)}` : '';
        return { term: written, text: `${name}${entry.summary} (${where}${range})` };
    }

    //
    // @param {string} line - The line of source
    // @param {number} column - Index into the line
    // @param {string} language - 'asm' or 'basic'
    // @returns {{term: string, text: string}|null}
    //
    function explain(line, column, language) {
        let match = null;
        for (const candidate of line.matchAll(PIECE)) {
            if (candidate.index <= column && column < candidate.index + candidate[0].length) {
                match = candidate;
                break;
            }
        }
        if (!match) return null;
        const piece = match[0];
        const start = match.index;
        const comment = commentStart(line, language);
        const inComment = comment >= 0 && start >= comment;

        if (piece.startsWith('{')) {
            const text = explainControlCode(piece);
            return text ? { term: piece, text } : null;
        }
        if (piece.endsWith(':')) {
            return inComment ? { term: piece, text: TAG_HELP[piece.slice(0, -1).toUpperCase()] } : null;
        }
        if (!inComment && insideQuotes(line, start)) return null;

        if (/^#?[$%\d]/.test(piece)) {
            const immediate = piece.startsWith('#');
            const written = immediate ? piece.slice(1) : piece;
            const value = written.startsWith('$') ? parseInt(written.slice(1), 16)
                : written.startsWith('%') ? parseInt(written.slice(1), 2) : Number(written);
            if (!Number.isInteger(value) || value > 0xFFFF) return null;
            if (immediate) {
                return { term: piece, text: `The value ${describeValue(value)} itself, not the memory at that address.` };
            }
            if (written.startsWith('%')) return { term: piece, text: `Binary for ${describeValue(value)}.` };
            const before = line.slice(0, start).toUpperCase();
            // In BASIC a big number is often a line number (at the start, or
            // after GOTO and friends) rather than an address. In a comment,
            // the editor's own rule decides (comment-concepts.js).
            const lineNumber = /^\s*$/.test(before)
                || /(GOTO|GOSUB|THEN|RUN|LIST|RESTORE)\s*(\d+\s*,\s*)*$/.test(before);
            const addressPosition = inComment
                ? written.startsWith('$') || isCommentAddress(value, language, line.slice(comment, start))
                : language === 'asm'
                    ? written.startsWith('$') || value >= 256
                    : !lineNumber && (value >= 1024 || /(POKE|PEEK\(|SYS|WAIT)\s*$/.test(before));
            return addressPosition ? explainAddress(value, written) : null;
        }

        const word = piece.toUpperCase();
        if (language === 'asm') {
            const mnemonic = MNEMONIC_HELP[word];
            if (mnemonic) {
                const flags = mnemonic.flags && mnemonic.flags !== '-' ? ` Flags: ${mnemonic.flags}.` : ' No flags change.';
                return {
                    term: word,
                    text: `${mnemonic.name}. ${mnemonic.summary}${flags} e.g. ${mnemonic.example}`
                };
            }
            const directive = DIRECTIVE_HELP[word.replace(/^[.!]/, '')];
            if (directive && !inComment) return { term: word, text: directive };
            if (REGISTER_HELP[word] && !inComment) return { term: word, text: REGISTER_HELP[word] };
            return null;
        }

        const keyword = basicKeywordAt(line, start, column);
        if (keyword) {
            const help = BASIC_HELP[keyword];
            return { term: keyword, syntax: help.syntax, text: help.summary };
        }
        if (inComment) return null;
        if (/^[A-Z]/.test(word)) {
            const kind = word.endsWith('$') ? 'A string variable'
                : word.endsWith('%') ? 'A whole-number (integer) variable' : 'A number variable';
            const name = word.replace(/[$%(]/g, '');
            const short = name.length > 2 ? ` Only its first two letters count: ${name.slice(0, 2)} is the same variable.` : '';
            return { term: word.replace(/\($/, ''), text: `${kind}.${short}` };
        }
        return null;
    }

    return { explain, loadAddresses };
}
