"""The editor's explain line: what the thing at the caret means."""

import json

import pytest

from tests.test_utils import (
    JS_STATIC_DIR,
    STATIC_DIR,
    create_mini_racer_context,
    eval_json,
    load_js_modules,
)

ADDRESS_ROWS = json.loads(
    (STATIC_DIR / "js" / "lab" / "address-help.json").read_text(encoding="utf-8")
)


@pytest.fixture(scope="module")
def explainer():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["basic-tokenizer.js", "comment-concepts.js"])
    load_js_modules(ctx, ["lab/code-help.js", "lab/code-explain.js"], JS_STATIC_DIR)
    # The page fetches the address index; here it is handed over directly.
    ctx.eval(
        f"""
        var addressRows = {json.dumps(ADDRESS_ROWS)};
        loadAddressHelp = async () => createAddressLookup(addressRows);
        var ready = false;
        var explainer = createExplainer({{
            addressHelpUrl: 'address-help.json', onReady: () => {{ ready = true; }}
        }});
        explainer.loadAddresses();
        """
    )
    return ctx


def explain(ctx, line, piece, language, offset=0):
    column = line.index(piece) + offset
    return eval_json(
        ctx,
        f"explainer.explain({json.dumps(line)}, {column}, {json.dumps(language)})",
    )


def test_addresses_load_once_and_say_when_ready(explainer):
    assert explainer.eval("ready")


def test_a_mnemonic_says_what_it_does_and_which_flags_it_sets(explainer):
    found = explain(explainer, "    LDA #$06", "LDA", "asm", 1)
    assert found["term"] == "LDA"
    assert "accumulator" in found["text"]
    assert "Flags: N Z" in found["text"]


def test_an_immediate_value_is_a_number_not_an_address(explainer):
    found = explain(explainer, "    LDA #$7F", "#$7F", "asm", 2)
    assert found["term"] == "#$7F"
    assert "127 = $7F = %01111111" in found["text"]


def test_an_address_in_code_or_a_comment_is_looked_up(explainer):
    code = explain(explainer, "    STA $D020     ; and $D021", "$D020", "asm")
    comment = explain(explainer, "    STA $D020     ; and $D021", "$D021", "asm")
    assert "order" in code["text"].lower() and "53280" in code["text"]
    assert "ackground" in comment["text"] and "53281" in comment["text"]


@pytest.mark.parametrize(
    ("line", "piece"),
    [
        ("1000 PRINT 1", "1000"),
        ("10 GOTO 1000", "1000"),
        ("10 ON X GOSUB 2000,3000", "3000"),
        ("10 FOR I=1 TO 300", "300"),
    ],
)
def test_basic_line_numbers_and_counts_are_not_addresses(explainer, line, piece):
    assert explain(explainer, line, piece, "basic") is None


def test_basic_addresses_after_poke_peek_and_sys_are_looked_up(explainer):
    poke = explain(explainer, "10 POKE 53280,0", "53280", "basic")
    peek = explain(explainer, "10 X=PEEK(1)", "(1)", "basic", 1)
    assert "$D020" in poke["text"]
    assert peek["term"] == "1"


def test_basic_keywords_need_no_spaces_between_them(explainer):
    found = explain(explainer, "10 PRINTCHR$(65)", "CHR$", "basic", 1)
    assert found["term"] == "CHR$"
    assert explain(explainer, "10 PRINTCHR$(65)", "PRINT", "basic")["term"] == "PRINT"


def test_a_variable_says_which_kind_it_is_and_what_counts_in_its_name(explainer):
    found = explain(explainer, "10 SCORE=0", "SCORE", "basic")
    assert "number variable" in found["text"]
    assert "SC" in found["text"]
    assert "string" in explain(explainer, '20 N$="ZAC"', "N$", "basic")["text"]


def test_control_codes_and_teaching_tags_are_explained(explainer):
    code = explain(explainer, '10 PRINT "{CLR}HI"', "{CLR}", "basic", 2)
    tag = explain(explainer, "; TRY: change the colour", "TRY:", "asm", 1)
    assert "clear" in code["text"].lower()
    assert tag["term"] == "TRY:" and "Run" in tag["text"]


def test_text_in_quotes_is_left_alone(explainer):
    assert explain(explainer, '10 PRINT "POKE 53280"', "53280", "basic") is None
