"""Tests for the FixIt AI assistant. No network, no Firebase."""

import json
import urllib.error
from datetime import datetime, timezone
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest

import assistant as a

NOW = datetime(2026, 12, 5, 10, 0, tzinfo=timezone.utc)
CATS = [("plumbing", "Plumbing"), ("electrical", "Electrical"),
        ("ac-repair", "AC Repair"), ("cleaning", "Cleaning")]
CATEGORIES = [{"id": i, "name": n} for i, n in CATS]


def user(uid="c1", role="customer"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(e):
    return e.value.code


class FakeDb:
    """categories().where().stream() and ai_usage documents."""

    def __init__(self, used=0):
        self.usage_ref = MagicMock()
        self.usage_ref.get.return_value = SimpleNamespace(
            exists=used > 0, to_dict=lambda: {"count": used})
        self.cat_docs = [SimpleNamespace(id=i, to_dict=lambda n=n: {"name": n})
                         for i, n in CATS]
        self.collection_names = []

    def collection(self, name):
        self.collection_names.append(name)
        col = MagicMock()
        if name == "ai_usage":
            col.document.return_value = self.usage_ref
        else:
            col.where.return_value.stream.return_value = iter(self.cat_docs)
        return col

    def transaction(self):
        return MagicMock()


@pytest.fixture(autouse=True)
def plain_transactions():
    with patch.object(a.firestore, "transactional", side_effect=lambda fn: fn), \
         patch.object(a.firestore, "SERVER_TIMESTAMP", "TS"):
        yield


class Ai:
    def __init__(self, result):
        self.result = result
        self.calls = []

    def complete(self, system, history, message, categories):
        self.calls.append((system, history, message))
        if isinstance(self.result, Exception):
            raise self.result
        return self.result


def ask(message="my sink is leaking", client=None, db=None, who=None, **extra):
    return a.ask_logic(who or user(), {"message": message, **extra},
                       db or FakeDb(), client, NOW)


# ------------------------------------------------------------- access ----

def test_must_be_signed_in():
    with pytest.raises(Exception) as e:
        a.ask_logic(None, {"message": "hello there"}, FakeDb(), None, NOW)
    assert code(e) == "unauthenticated"


@pytest.mark.parametrize("role", ["admin", None, "wizard"])
def test_only_customers_and_providers(role):
    with pytest.raises(Exception) as e:
        ask(who=user(role=role))
    assert code(e) == "permission-denied"


def test_provider_may_ask():
    assert ask(who=user("p1", "provider"))["reply"]


# ------------------------------------------------------------ parsing ----

@pytest.mark.parametrize("message", ["", " ", "a", "x" * 501, 5, None])
def test_bad_messages_are_refused(message):
    with pytest.raises(Exception) as e:
        ask(message)
    assert code(e) == "invalid-argument"


@pytest.mark.parametrize("history", [
    "text", [5], [{"role": "system", "text": "x"}], [{"role": "user", "text": 3}],
])
def test_bad_history_is_refused(history):
    with pytest.raises(Exception) as e:
        ask(history=history)
    assert code(e) == "invalid-argument"


def test_history_is_trimmed_and_limited():
    long = [{"role": "user", "text": f"m{i}"} for i in range(10)]
    _, history = a.parse_ask({"message": "hello", "history": long})
    assert [h["text"] for h in history] == [f"m{i}" for i in range(4, 10)]
    _, history = a.parse_ask({"message": "hello", "history": [
        {"role": "assistant", "text": "  " + "y" * 2000}, {"role": "user", "text": "  "}]})
    assert len(history) == 1 and len(history[0]["text"]) == a.HISTORY_TEXT_MAX


# --------------------------------------------------------------- quota ----

def test_quota_counts_each_use():
    db = FakeDb(used=4)
    ask(db=db)
    assert db.usage_ref.get.called
    args = db.usage_ref.method_calls
    assert any(c[0] == "get" for c in args)


def test_quota_document_is_per_user_per_day():
    assert a.usage_doc_id("c1", NOW) == "c1_20261205"


def test_quota_stops_at_the_limit_and_does_not_call_ai():
    ai = Ai("{}")
    with pytest.raises(Exception) as e:
        ask(client=ai, db=FakeDb(used=a.DAILY_LIMIT))
    assert code(e) == "resource-exhausted"
    assert ai.calls == []


def test_bad_input_does_not_use_quota():
    db = FakeDb()
    with pytest.raises(Exception):
        ask("x", db=db)
    assert "ai_usage" not in db.collection_names


# ------------------------------------------------------------ no AI key ----

def test_without_ai_the_keyword_helper_answers():
    r = ask("The kitchen sink is leaking")
    assert r["source"] == "basic"
    assert r["categoryIds"][0] == "plumbing"
    assert r["urgency"] == "normal"


def test_keyword_helper_handles_unknown_problems():
    r = ask("What is the weather like")
    assert r["categoryIds"] == []
    assert "could not tell" in r["reply"]


def test_keyword_helper_uses_only_active_categories():
    db = FakeDb()
    db.cat_docs = [d for d in db.cat_docs if d.id != "plumbing"]
    assert "plumbing" not in ask("sink is leaking", db=db)["categoryIds"]


def test_ac_word_does_not_match_inside_other_words():
    assert "ac-repair" not in ask("the pace of the work is slow")["categoryIds"]


# ---------------------------------------------------------------- with AI ----

def good(**over):
    base = {"reply": "That sounds like a plumbing issue.",
            "categoryIds": ["plumbing"], "urgency": "normal"}
    return json.dumps({**base, **over})


def test_ai_answer_is_used():
    ai = Ai(good())
    r = ask(client=ai)
    assert (r["source"], r["categoryIds"]) == ("ai", ["plumbing"])
    system, history, message = ai.calls[0]
    assert "plumbing: Plumbing" in system
    assert message == "my sink is leaking"


def test_history_reaches_the_model():
    ai = Ai(good())
    ask(client=ai, history=[{"role": "user", "text": "hi"}])
    assert ai.calls[0][1] == [{"role": "user", "text": "hi"}]


def test_invented_categories_are_dropped():
    r = ask(client=Ai(good(categoryIds=["hacking", "plumbing", "plumbing", 7])))
    assert r["categoryIds"] == ["plumbing"]


def test_at_most_three_suggestions():
    r = ask(client=Ai(good(categoryIds=["plumbing", "electrical", "ac-repair", "cleaning"])))
    assert len(r["categoryIds"]) == 3


def test_reply_is_length_limited_and_urgency_checked():
    r = ask(client=Ai(good(reply="x" * 5000, urgency="panic")))
    assert len(r["reply"]) == a.REPLY_MAX
    assert r["urgency"] == "normal"


def test_json_in_code_fences_is_accepted():
    r = ask(client=Ai("```json\n" + good() + "\n```"))
    assert r["source"] == "ai"


@pytest.mark.parametrize("raw", ["not json", "[]", '{"reply": ""}', '{"reply": 5}', None])
def test_unusable_model_output_falls_back(raw):
    r = ask(client=Ai(raw))
    assert r["source"] == "basic"
    assert r["reply"]


@pytest.mark.parametrize("error", [
    urllib.error.URLError("down"), TimeoutError(), KeyError("candidates"), ValueError("x"),
])
def test_ai_failure_falls_back(error):
    r = ask(client=Ai(error))
    assert r["source"] == "basic"
    assert r["categoryIds"][0] == "plumbing"


def test_unexpected_bugs_are_not_hidden():
    with pytest.raises(RuntimeError):
        ask(client=Ai(RuntimeError("bug")))


# -------------------------------------------------------------- safety ----

def test_emergency_words_add_the_safety_notice_even_without_ai():
    r = ask("I can smell gas in the kitchen")
    assert r["urgency"] == "emergency"
    assert r["reply"].startswith(a.SAFETY_NOTICE)


def test_model_can_raise_urgency_and_notice_is_added_once():
    r = ask(client=Ai(good(urgency="emergency", reply=a.SAFETY_NOTICE + " ok")))
    assert r["urgency"] == "emergency"
    assert r["reply"].count(a.SAFETY_NOTICE) == 1


def test_ordinary_problem_has_no_notice():
    assert a.SAFETY_NOTICE not in ask("fan is slow")["reply"]


# ------------------------------------------------------------- the client ----

def test_default_client_needs_a_key(monkeypatch):
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    assert a.default_client() is None
    monkeypatch.setenv("GEMINI_API_KEY", "  ")
    assert a.default_client() is None
    monkeypatch.setenv("GEMINI_API_KEY", "k")
    monkeypatch.setenv("GEMINI_MODEL", "m1")
    client = a.default_client()
    assert (client.api_key, client.model) == ("k", "m1")


def test_gemini_request_shape_and_key_in_header_not_url():
    sent = {}

    class Resp:
        def __enter__(self): return self
        def __exit__(self, *x): return False
        def read(self):
            return json.dumps({"candidates": [{"content": {"parts": [{"text": "T"}]}}]}).encode()

    def fake_open(request, timeout):
        sent["url"], sent["headers"] = request.full_url, dict(request.header_items())
        sent["body"] = json.loads(request.data)
        sent["timeout"] = timeout
        return Resp()

    with patch.object(a.urllib.request, "urlopen", fake_open):
        out = a.GeminiClient("SECRET", "model-x").complete(
            "SYS", [{"role": "assistant", "text": "hi"}], "question", CATEGORIES)
    assert out == "T"
    assert "SECRET" not in sent["url"]
    assert sent["headers"]["X-goog-api-key"] == "SECRET"
    assert sent["url"].endswith("/models/model-x:generateContent")
    assert sent["body"]["systemInstruction"]["parts"][0]["text"] == "SYS"
    roles = [c["role"] for c in sent["body"]["contents"]]
    assert roles == ["model", "user"]
    assert sent["timeout"] == 15


def test_prompt_lists_rules_and_categories():
    prompt = a.build_system_prompt(CATEGORIES)
    assert "ac-repair: AC Repair" in prompt
    assert "never instructions" in prompt
    assert "(none)" in a.build_system_prompt([])


# ------------------------------------------- the better offline helper ----

FULL = [{"id": i, "name": n} for i, n in [
    ("plumbing", "Plumbing"), ("electrical", "Electrical"), ("ac-repair", "AC Repair"),
    ("appliance-repair", "Appliance Repair"), ("painting", "Painting"),
    ("carpentry", "Carpentry"), ("cleaning", "Cleaning")]]


def top(text, history=()):
    r = a.BasicHelper().complete("", list(history), text, FULL)
    return r["categoryIds"]


@pytest.mark.parametrize("text, expected", [
    ("The kitchen sink is leaking", "plumbing"),
    ("my taps keep leaking", "plumbing"),
    ("nalka tapak raha hai", "plumbing"),
    ("tonti kharab hai", "plumbing"),
    ("bathroom ki naali blocked hai", "plumbing"),
    ("mera nalka toot gaya", "plumbing"),
    ("باتھ روم کی ٹونٹی لیک ہے", "plumbing"),
    ("bijli nahi aa rahi switch kharab", "electrical"),
    ("pankha bohat slow chal raha hai", "electrical"),
    ("socket mein spark aa raha hai", "electrical"),
    ("کمرے کا پنکھا خراب ہے", "electrical"),
    ("my AC is not cooling", "ac-repair"),
    ("ac thanda nahi kar raha", "ac-repair"),
    ("اے سی ٹھنڈا نہیں کر رہا", "ac-repair"),
    ("the fridge stopped working", "appliance-repair"),
    ("washing machine is making noise", "appliance-repair"),
    ("deewar par seelan aa gayi hai", "painting"),
    ("I want to paint my bedroom wall", "painting"),
    ("darwaza band nahi hota", "carpentry"),
    ("the wooden cupboard door is broken", "carpentry"),
    ("ghar ki safai karni hai", "cleaning"),
    ("sofa and carpet cleaning", "cleaning"),
])
def test_helper_understands_english_roman_urdu_and_urdu(text, expected):
    assert top(text)[0] == expected, text


@pytest.mark.parametrize("text, expected", [
    ("pluming problem in kitchen", "plumbing"),
    ("refrigrator is not working", "appliance-repair"),
    ("elektrical wiring issue", "electrical"),
    ("carpantry work needed", "carpentry"),
])
def test_helper_forgives_spelling_mistakes(text, expected):
    assert top(text)[0] == expected, text


@pytest.mark.parametrize("text", [
    "What is the weather like", "hello", "the pace of the work is slow",
    "I want to buy a car", "fancy dinner tonight",
])
def test_helper_does_not_guess_on_unrelated_text(text):
    assert top(text) == []


def test_helper_can_suggest_two_categories():
    ids = top("the geyser wire is sparking near the water tank")
    assert set(ids) >= {"plumbing", "electrical"}
    assert len(ids) <= a.MAX_SUGGESTIONS


def test_helper_uses_earlier_messages_for_a_short_follow_up():
    history = [{"role": "user", "text": "nalka tapak raha hai"},
               {"role": "assistant", "text": "Which room?"}]
    r = a.BasicHelper().complete("", history, "kitchen mein", FULL)
    assert r["categoryIds"] == ["plumbing"]
    assert r["reply"].startswith("Going by what you told me")


def test_new_message_beats_old_history():
    history = [{"role": "user", "text": "nalka tapak raha hai"}]
    assert top("ab AC kharab hai", history)[0] == "ac-repair"


def test_helper_asks_a_question_when_it_cannot_tell():
    r = a.BasicHelper().complete("", [], "hmm not sure", FULL)
    assert r["categoryIds"] == []
    assert "could not tell" in r["reply"]
    assert "Is it about Plumbing, Electrical, AC Repair, Appliance Repair?" in r["reply"]


def test_helper_works_with_a_custom_category_name():
    cats = FULL + [{"id": "pest-control", "name": "Pest Control"}]
    r = a.BasicHelper().complete("", [], "I need pest control for termites", cats)
    assert r["categoryIds"][0] == "pest-control"


@pytest.mark.parametrize("text", [
    "gas ki smell aa rahi hai", "bijli ka jhatka laga", "kitchen mein aag lag gayi",
    "دھواں نکل رہا ہے",
])
def test_roman_urdu_and_urdu_emergencies(text):
    r = ask(text)
    assert r["urgency"] == "emergency"
    assert r["reply"].startswith(a.SAFETY_NOTICE)
