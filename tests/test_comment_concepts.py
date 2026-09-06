"""Teaching comments: the convention the programs follow, as the editor reads it."""

import json

import pytest

from tests.test_utils import create_mini_racer_context, eval_json, load_js_modules


@pytest.fixture(scope="module")
def concepts():
    ctx = create_mini_racer_context()
    load_js_modules(ctx, ["basic-tokenizer.js", "comment-concepts.js"])
    return ctx


def kinds(ctx, source, language):
    roles = eval_json(
        ctx,
        f"classifyLines({json.dumps(source.split(chr(10)))}, {json.dumps(language)})",
    )
    return roles, [role and role["kind"] for role in roles]


def pieces(ctx, text, language):
    return eval_json(ctx, f"markComment({json.dumps(text)}, {json.dumps(language)})")


def test_a_heading_starts_a_card_that_lasts_until_code(concepts):
    roles, found = kinds(
        concepts,
        "; == Raster interrupts ==\n; The VIC-II can interrupt\n;\n; the CPU.\n"
        "    SEI\n; Just a comment",
        "asm",
    )
    assert found == ["heading", "body", "body", "body", None, None]
    assert roles[0]["first"] and roles[3]["last"]
    assert not roles[1]["first"] and not roles[2]["last"]


def test_tags_are_callouts_inside_a_card_or_on_their_own(concepts):
    roles, found = kinds(
        concepts,
        "; == Sprites ==\n; Eight of them.\n; TRY: change 4 to 255\n;     for all eight.\n"
        ";\n; Back in the card.\n    LDA #1\n; WATCH: the border\n; and the screen",
        "asm",
    )
    assert found == [
        "heading",
        "body",
        "try",
        "try",
        "body",
        "body",
        None,
        "watch",
        "watch",
    ]
    # A callout is its own block within the card.
    assert roles[1]["last"] and roles[2]["first"] and roles[3]["last"]
    assert roles[4]["first"] and roles[7]["first"] and roles[8]["last"]


def test_basic_rem_lines_follow_the_same_convention(concepts):
    _, found = kinds(
        concepts,
        "10 REM == Sprites ==\n20 REM Eight hardware sprites\n"
        "30 POKE 53269,4: REM WATCH: sprite 2 appears\n"
        '40 rem note: 832 is the cassette buffer\n50 PRINT "REM"',
        "basic",
    )
    assert found == ["heading", "body", None, "note", None]


def test_comment_pieces_pick_out_tags_addresses_values_and_code(concepts):
    text = "; WATCH: STA $D020 puts #$06 there 50 times a second, and BIT reads it"
    found = pieces(concepts, text, "asm")
    assert "".join(piece["text"] for piece in found) == text
    marked = {piece["text"]: piece["kind"] for piece in found if piece["kind"]}
    assert marked == {
        "WATCH:": "tag-watch",
        "STA": "code",
        "$D020": "addr",
        "#$06": "value",
        "BIT": "code",
    }


def test_decimal_addresses_are_basics_but_years_are_not(concepts):
    basic = pieces(concepts, " POKE 53280 FIRST SOLD IN 1982", "basic")
    asm = pieces(concepts, "; 53280 is $D020", "asm")
    assert [p["text"] for p in basic if p["kind"] == "addr"] == ["53280"]
    assert [p["text"] for p in asm if p["kind"] == "addr"] == ["$D020"]


def test_counts_factors_and_line_numbers_in_basic_prose_are_not_addresses(concepts):
    text = " FOR D=1 TO 3000: NEXT, F/1024, GOTO 1500, line 1200, 440 Hz, POKE 646,1 then 55296"
    found = pieces(concepts, text, "basic")
    assert [p["text"] for p in found if p["kind"] == "addr"] == ["646", "55296"]


def test_a_rule_of_equals_signs_is_not_a_heading(concepts):
    _, found = kinds(concepts, "; ==========\n; ALIEN ARMADA\n; ==========", "asm")
    assert found == [None, None, None]


def test_a_heading_is_marked_with_its_title(concepts):
    found = pieces(concepts, "; == Raster interrupts ==", "asm")
    assert [(piece["text"], piece["kind"]) for piece in found] == [
        ("; ", None),
        ("==", "mark"),
        (" Raster interrupts ", "title"),
        ("==", "mark"),
    ]


def test_keywords_that_are_also_english_stay_plain_in_basic_prose(concepts):
    found = pieces(concepts, " TO PRINT AND GO TO THE NEXT ROW, POKE 2042", "basic")
    marked = {piece["text"]: piece["kind"] for piece in found if piece["kind"]}
    assert marked == {"PRINT": "code", "NEXT": "code", "POKE": "code", "2042": "addr"}
