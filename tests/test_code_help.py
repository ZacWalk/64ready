"""The code editors' one-line help: what it covers and how addresses resolve."""

import json

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)
from tools.gen_address_help import (
    ADDRESS_HELP,
    MEMMAP_DATA,
    book_summary,
    build_address_help,
)

# The instructions in MOS's own documentation; anything else is undocumented.
DOCUMENTED = set(
    "ADC AND ASL BCC BCS BEQ BIT BMI BNE BPL BRK BVC BVS CLC CLD CLI CLV CMP CPX"
    " CPY DEC DEX DEY EOR INC INX INY JMP JSR LDA LDX LDY LSR NOP ORA PHA PHP PLA"
    " PLP ROL ROR RTI RTS SBC SEC SED SEI STA STX STY TAX TAY TSX TXA TXS TYA".split()
)
UNDOCUMENTED = set(
    "LAX SAX DCP ISC ISB SLO RLA SRE RRA ANC ALR ARR SBX AXS LXA LAS ANE XAA SHA"
    " SHX SHY TAS JAM KIL".split()
)

# Every three-letter word the assembler takes as a mnemonic, plus its opcode
# table: asking the assembler itself also catches names it maps elsewhere.
ACCEPTED_MNEMONICS = r"""
(() => {
    const words = new Set(Object.keys(OPCODES));
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    const assembler = new Assembler();
    for (const a of letters) for (const b of letters) for (const c of letters) {
        try {
            if (assembler.parseLine(a + b + c).mnemonic) words.add(a + b + c);
        } catch (e) {
            // Not an instruction.
        }
    }
    return [...words].sort();
})()
"""

# Assembles each word's examples, one per line, after the symbols they use.
ASSEMBLE_EXAMPLES = r"""
(words, prelude) => words.flatMap(word => {
    const lines = [prelude, ...MNEMONIC_HELP[word].example.split(' · '), 'DONE: RTS'];
    const result = new Assembler().assemble(lines.join('\n'));
    return result.success ? [] : [[word, result.errors]];
})
"""
EXAMPLE_SYMBOLS = "TABLE = $C000\nCOUNT = $C100\nLOOP:"


@pytest.fixture(scope="module")
def help_context():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["basic-tokenizer.js", "assembler.js"])
    load_js_modules(ctx, ["lab/code-help.js"], JS_STATIC_DIR)
    rows = ADDRESS_HELP.read_text(encoding="utf-8")
    ctx.eval(f"var addressHelp = createAddressLookup({rows});")
    return ctx


@pytest.fixture(scope="module")
def accepted_mnemonics(help_context):
    return eval_json(help_context, ACCEPTED_MNEMONICS)


def lookup(ctx, text):
    return eval_json(ctx, f"addressHelp.lookup(parseAddress({json.dumps(text)}))")


def test_every_mnemonic_the_assembler_accepts_has_help(
    help_context, accepted_mnemonics
):
    mnemonic_help = eval_json(help_context, "MNEMONIC_HELP")
    assert DOCUMENTED <= set(accepted_mnemonics)
    assert [word for word in accepted_mnemonics if word not in mnemonic_help] == []
    assert UNDOCUMENTED <= set(mnemonic_help)
    documented = {
        word for word, entry in mnemonic_help.items() if not entry.get("undocumented")
    }
    assert documented == DOCUMENTED
    aliases = {
        word: entry["aliasOf"]
        for word, entry in mnemonic_help.items()
        if "aliasOf" in entry
    }
    alias_targets = set(aliases.values())
    assert alias_targets <= set(mnemonic_help) and not alias_targets & set(aliases)
    for word, entry in mnemonic_help.items():
        assert entry["name"] and entry["example"], word
        assert 0 < len(entry["summary"]) <= 130, word
        flags = entry["flags"].split()
        in_order = [flag for flag in "NVDIZC" if flag in flags]
        assert entry["flags"] == "-" or (flags and flags == in_order), word


def test_examples_assemble(help_context, accepted_mnemonics):
    failures = eval_json(
        help_context,
        f"({ASSEMBLE_EXAMPLES})({json.dumps(accepted_mnemonics)},"
        f" {json.dumps(EXAMPLE_SYMBOLS)})",
    )
    assert failures == []


def test_every_basic_token_and_reserved_variable_has_help(help_context):
    missing = eval_json(
        help_context,
        "[...BASIC_KEYWORDS, 'TI', 'TI$', 'ST'].filter(word => !BASIC_HELP[word])",
    )
    assert missing == []
    for word, entry in eval_json(help_context, "BASIC_HELP").items():
        assert entry["syntax"] and entry["example"], word
        assert 0 < len(entry["summary"]) <= 140, word


def test_every_control_code_name_has_help_quoting_its_code(help_context):
    wrong = eval_json(
        help_context,
        """[...CONTROL_CODES]
            .filter(([name, code]) => !CONTROL_CODE_HELP[name]?.includes(`CHR$(${code})`))
            .map(([name]) => name)""",
    )
    assert wrong == []


@pytest.mark.parametrize(
    ("code", "expected"),
    [
        ("{CLR}", "Clears the screen"),
        ("{147}", "Clears the screen"),
        ("{ 3 down }", "Moves the cursor down one row (CHR$(17)). Typed 3 times."),
        ("{DOWN*3}", "Moves the cursor down one row (CHR$(17)). Typed 3 times."),
        ("{LIGHT GREY}", "light grey (C=+8, CHR$(155))"),
        ("{200}", "PETSCII code 200 (CHR$(200))"),
        ("{NOPE}", None),
        ("{3 NOPE}", None),
    ],
)
def test_control_codes_are_explained_in_every_form(help_context, code, expected):
    explained = eval_json(help_context, f"explainControlCode({json.dumps(code)})")
    if expected is None:
        assert explained is None
    else:
        assert expected in explained


@pytest.mark.parametrize("text", ["$D020", "$d020", "53280"])
def test_border_colour_register_resolves_from_hex_and_decimal(help_context, text):
    entry = lookup(help_context, text)
    assert (entry["start"], entry["end"], entry["label"]) == (0xD020, 0xD020, "EXTCOL")
    assert entry["summary"].startswith("Border colour")


@pytest.mark.parametrize(
    ("text", "start", "label"),
    [
        ("$FFD2", 0xFFD2, "CHROUT"),
        ("$FFE4", 0xFFE4, "GETIN"),
        ("$0400", 0x0400, "VICSCN"),
        ("1024", 0x0400, "VICSCN"),
        ("$D021", 0xD021, "BGCOL0"),
        ("$D012", 0xD012, "RASTER"),
        ("$D800", 0xD800, "COLOUR RAM"),
        ("$0315", 0x0314, "CINV"),
        ("$07FA", 0x07FA, "SPRITE 2 PTR"),
        ("$0001", 0x0001, "R6510"),
        ("$EA31", 0xEA31, "IRQ HANDLER"),
        ("$E544", 0xE544, "CLEAR SCREEN"),
        ("$FB", 0x00FB, "FREKZP"),
        ("49152", 0xC000, "FREE RAM"),
    ],
)
def test_everyday_addresses_resolve(help_context, text, start, label):
    entry = lookup(help_context, text)
    assert (entry["start"], entry["label"]) == (start, label)
    assert entry["summary"]


def test_every_chip_register_vector_and_kernal_entry_has_its_own_note(help_context):
    addresses = [
        *range(0x0000, 0x0002),
        *range(0x0314, 0x031A),
        *range(0x07F8, 0x0800),
        *range(0xD000, 0xD02F),
        *range(0xD400, 0xD41D),
        *range(0xDC00, 0xDC10),
        *range(0xDD00, 0xDD10),
        *range(0xFF81, 0xFFF4, 3),
    ]
    entries = eval_json(
        help_context, f"{json.dumps(addresses)}.map(a => addressHelp.lookup(a))"
    )
    # A register is one byte and a vector two; anything wider is a chip or region.
    too_broad = [
        f"${address:04X}"
        for address, entry in zip(addresses, entries)
        if entry is None or entry["end"] - entry["start"] > 1
    ]
    assert too_broad == []


def test_the_narrowest_range_wins(help_context):
    help_context.eval(
        """var nested = createAddressLookup([
            [0x10, 0x1F, 'OUTER', 'Outer.'],
            [0x0000, 0xFFFF, 'ALL', 'Everything.'],
            [0x14, 0x14, 'ONE', 'One byte.'],
            [0x12, 0x15, 'INNER', 'Inner.'],
        ]);
        var gap = createAddressLookup([[0x10, 0x1F, 'OUTER', 'Outer.']]);"""
    )
    labels = eval_json(
        help_context,
        "[0x14, 0x13, 0x10, 0x20].map(a => nested.lookup(a).label)",
    )
    assert labels == ["ONE", "INNER", "OUTER", "ALL"]
    outside = eval_json(help_context, "[5, -1, 0x10000, 1.5, null].map(gap.lookup)")
    assert outside == [None] * 5
    # The real index: a byte inside a range, a register inside its chip.
    assert lookup(help_context, "$0069")["label"] == "ARGEXP"
    assert lookup(help_context, "$006A")["label"] == "ARGHO"
    assert lookup(help_context, "$07E8")["label"] == "UNUSED"
    assert lookup(help_context, "$D41D")["label"] == "UNUSED"
    assert lookup(help_context, "$D100")["label"] == "VIC-II"
    assert lookup(help_context, "$DC10")["label"] == "CIA 1"


@pytest.mark.parametrize(
    ("text", "address"),
    [
        ("$D020", 0xD020),
        ("$d020", 0xD020),
        ("53280", 53280),
        ("$FB", 0xFB),
        ("$0", 0),
        ("0", 0),
        ("65535", 0xFFFF),
        (" $0400 ", 0x0400),
        ("65536", None),
        ("$10000", None),
        ("#$05", None),
        ("D020", None),
        ("$", None),
        ("", None),
        ("-1", None),
        ("12.5", None),
        ("$D020,X", None),
        ("0xD020", None),
        ("%1010", None),
        ("LOOP", None),
    ],
)
def test_parse_address(help_context, text, address):
    assert eval_json(help_context, f"parseAddress({json.dumps(text)})") == address


def test_book_summaries_are_one_readable_sentence():
    hyphenated = {
        "title": "",
        "description": "Adds one string onto the end of an-\nother (A$+B$). Then more.",
    }
    expected = "Adds one string onto the end of another (A$+B$)."
    assert book_summary(hyphenated) == expected
    long_title = {"title": "Pointer " * 30, "description": ""}
    summary = book_summary(long_title)
    assert len(summary) <= 140 and summary.endswith("Pointer…")


def test_generated_address_help_is_reproducible_and_compact():
    entries = json.loads(MEMMAP_DATA.read_text(encoding="utf-8"))["entries"]
    published = json.loads(ADDRESS_HELP.read_text(encoding="utf-8"))
    assert published == build_address_help(entries)
    assert ADDRESS_HELP.stat().st_size < 150_000
    starts = [row[0] for row in published]
    assert starts == sorted(starts)
    assert len({(row[0], row[1]) for row in published}) == len(published)
    assert all(
        0 <= start <= end <= 0xFFFF and label and 0 < len(summary) <= 140
        for start, end, label, summary in published
    )
