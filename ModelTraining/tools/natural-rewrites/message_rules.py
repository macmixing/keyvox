"""What a teacher-written message must look like, and how its details are varied."""
import re

from blocked_words import holds_blocked_word
from jsonl import read_jsonl

ODD_PUNCTUATION = r"[—–;…*#]|\.\.\."
# Phrases that mark a correction, and words that may follow one before the right detail.
MARKER = re.compile(
    r"\b(no wait|wait no|sorry|i mean|actually|scratch that|or rather|rather|make that|no|wait"
    r"|well|correction)\b"
)
AFTER_MARKER_WORDS = {
    "um", "uh", "er", "hm", "no", "wait", "sorry", "i", "mean", "actually",
}
# Words the Polished version may add or drop freely.
FREE_WORDS = set(
    "the a an and or but so because that which who when while if of to in on at for with from by "
    "as is was were are be been being am it its this these those my your his her our their we you "
    "he she they i do does did have has had can could will would should just about into over then "
    "than up out not no like know mean basically really okay well going want got gotta gonna wanna "
    "kinda sorta lemme gimme ain't isn't aren't wasn't weren't don't doesn't didn't there here "
    "what how said says goes went say all me him them us i'm i'd i've i'll you're it's that's "
    "we're they're he's she's let actually right anyway kind sort yeah anything nothing any never "
    "ever saw seen come came give gave let let's".split()
)


def plain_words(text):
    return re.findall(r"[a-z0-9$%']+", text.lower().replace("’", "'"))


def is_subsequence(short, long):
    """Whether all of the words appear in the longer list, in order."""
    remaining = iter(long)
    return all(word in remaining for word in short)


def app_forms(text):
    """Writes quotes, times and percentages the way the app does.

    A target in another form would teach the adapter to undo the app's own cleanup.
    """

    def clock_time(match):
        ends_sentence = match[4] and (
            match.end() == len(match.string)
            or re.match(r"\s+[A-Z\"]|\s*$", match.string[match.end() :])
        )
        minutes = match[2] or ":00"
        return f"{match[1]}{minutes} {match[3].upper()}M" + ("." if ends_sentence else "")

    text = text.translate(str.maketrans("’‘“”", "''\"\"")).strip()
    text = re.sub(
        r"\b(\d{1,2})(:\d\d)? ?([ap])(?:m\b|\.m\b(\.?))", clock_time, text, flags=re.I
    )
    return re.sub(r"\b(\d[\d,.]*) percent\b", r"\1%", text)


def good_clean(text):
    """Whether a finished message is punctuated, capitalized and formatted as a target should be."""
    if re.search(r"[—–;…*#•_]|\.\.\.|[^\x00-\x7fé°£€ñü]", text):
        return False
    if re.search(r"\b(um|uh|er|hm|umm|uhh)\b", text, re.I):
        return False
    lines = [line for line in text.split("\n") if line.strip()]
    for line in lines:
        first = re.sub(r"^\d+\. ", "", line)[0]
        if not (first.isupper() or first.isdigit() or first in "$\"'"):
            return False
    if len(lines) == 1 and not re.search(r"[.!?][\"']?$", text):
        return False
    without_abbreviations = re.sub(r"\b(a\.m|p\.m|vs|etc|Dr|Mr|Mrs|Ms|St)\. ", "", text)
    if re.search(r"[a-z][.!?] [a-z]", without_abbreviations):
        return False
    if re.search(r"\bi\b(?!\.)", text) or re.search(r" ,|\s{3,}| \.", text):
        return False
    # Amounts, times and counts of ten or more must already be in digits, or the target teaches
    # the wrong form.
    if re.search(
        r"\b(ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen"
        r"|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)\b",
        text,
        re.I,
    ):
        return False
    if re.search(
        r"\b(one|two|three|four|five|six|seven|eight|nine|hundred|thousand) "
        r"(dollars?|bucks|cents|o'clock|thirty|fifteen|p\.?m|a\.?m)\b"
        r"|\bat (one|two|three|four|five|six|seven|eight|nine)\b(?! of)",
        text,
        re.I,
    ):
        return False
    for line in lines:
        if any(len(sentence.split()) > 42 for sentence in re.split(r"(?<=[.!?])\s", line)):
            return False
    if re.search(r"^1\. ", text, re.M) and not re.search(r"\n\n1\. ", text):
        return False
    # A list flattened onto one line.
    if (
        re.search(r"[^\n] [12]\. \S", text)
        and re.search(r"(^|\W)1\. ", text)
        and re.search(r"(^|\W)2\. ", text)
    ):
        return False
    # An unbalanced quote, or a single word.
    if text.count('"') % 2 or len(text.split()) < 2:
        return False
    return not holds_blocked_word(text)


def corrections_end_right(clean_words, spoken_words):
    """Whether every correction ends on the words that stay.

    After the marker comes the original text, and the dropped words come before it.
    """
    clean, spoken = " ".join(clean_words), " ".join(spoken_words)
    if len(MARKER.findall(spoken)) <= len(MARKER.findall(clean)):
        return True
    for marker in MARKER.finditer(spoken):
        if clean.count(marker[0]) >= spoken.count(marker[0]):
            continue
        before = spoken[: marker.start()].split()
        after = spoken[marker.end() :].split()
        while after and after[0] in AFTER_MARKER_WORDS:
            after = after[1:]
        if not after:
            return False
        if not any(
            word == after[0]
            and k <= len(before)
            and is_subsequence(clean_words[:k], before)
            and is_subsequence(clean_words[k:], after)
            for k, word in enumerate(clean_words)
        ):
            return False
    return True


def good_spoken(clean, spoken):
    """Whether a spoken version only adds words to the finished one."""
    clean_words, spoken_words = plain_words(clean), plain_words(spoken)
    return (
        corrections_end_right(clean_words, spoken_words)
        and spoken != clean
        and "\n" not in clean
        and is_subsequence(clean_words, spoken_words)
        and len(clean_words) < len(spoken_words) <= len(clean_words) * 1.6 + 8
        and not re.search(r"[—–;…*(\[]|\.\.\.", spoken)
        and not holds_blocked_word(spoken)
    )


def numbers(text):
    return sorted(re.findall(r"\$?\d[\d,.:]*\d%?|\$?\d%?", text))


def stem(word):
    return re.sub(r"(ing|ed|es|s|ly|'s|n't)$", "", word)


def has_negation(words):
    return any(
        word in ("not", "never", "no", "nothing", "nobody") or word.endswith("n't")
        for word in words
    )


def good_polished(clean, polished):
    """Whether a Polished version is a light edit that keeps every fact."""
    if re.search(ODD_PUNCTUATION, polished) and not re.search(ODD_PUNCTUATION, clean):
        return False
    if numbers(clean) != numbers(polished) or clean.count("\n") != polished.count("\n"):
        return False
    if ("?" in clean) != ("?" in polished):
        return False
    clean_words, polished_words = plain_words(clean), plain_words(polished)
    clean_stems = {stem(word) for word in clean_words}
    polished_stems = {stem(word) for word in polished_words}
    added = [w for w in polished_words if stem(w) not in clean_stems and w not in FREE_WORDS]
    lost = [w for w in clean_words if stem(w) not in polished_stems and w not in FREE_WORDS]
    count = len(clean_words)
    if len(added) > max(1, count * 0.05):
        return False
    if len(lost) > max(1 if count > 8 else 0, count * 0.06):
        return False
    if re.search(r"\b(ain't|gonna|wanna|gotta|kinda|lemme|gimme|dunno|um|uh)\b", polished, re.I):
        return False
    if has_negation(clean_words) != has_negation(polished_words):
        return False
    if holds_blocked_word(polished):
        return False
    starts_well = polished[:1].isupper() or not polished[:1].isalpha()
    return 0.72 <= len(polished_words) / len(clean_words) <= 1.2 and starts_well


def vary(texts, rng):
    """The same message with other amounts and clock times, swapped alike in every version of it.

    The first text decides which details change. Versions that are None stay None.
    """
    first = texts[0]
    swaps = {}
    # The amount ends on a digit, so a comma after it stays in the message.
    amount = r"\$\d(?:[\d,]*\d)?(?![\d.,]*\d)(?! ?(?:million|billion|k\b))"
    for dollars in dict.fromkeys(re.findall(amount, first)):
        draw = rng.random()
        if draw < 0.25:
            n = rng.randint(2, 99)
        elif draw < 0.5:
            n = rng.choice([rng.randint(100, 999), rng.randint(2, 19) * 50])
        elif draw < 0.72:
            n = rng.choice([rng.randint(1000, 9999), rng.randint(11, 99) * 100])
        else:
            n = rng.choice(
                [
                    rng.randint(10, 99) * 1000,
                    rng.randint(100, 160) * 1000,
                    rng.randint(10000, 250000),
                ]
            )
        swaps[dollars] = f"${n:,}"
    for time in dict.fromkeys(re.findall(r"\b\d{1,2}:\d\d\b", first)):
        hour = rng.randint(1, 12)
        minutes = ["00", "15", "30", "45", "05", "10", "20", "40", str(rng.randint(10, 59))]
        swaps[time] = f"{hour}:{rng.choice(minutes)}"
    if not swaps:
        return texts
    details = sorted((re.escape(old) + r"(?![\d,.]*\d)" for old in swaps), key=len, reverse=True)
    pattern = re.compile("|".join(details))
    return [text and pattern.sub(lambda match: swaps[match[0]], text) for text in texts]


def message_key(clean):
    """Names a message, so that everything made from it can be kept together."""
    return clean[:60]


def checked_versions(row):
    """The finished, spoken and Polished versions of a teacher row.

    The spoken or Polished one is None when it is missing or fails its check.
    Returns None when the finished message itself fails.
    """
    clean = app_forms(row["clean"])
    if not good_clean(clean):
        return None
    spoken, polished = app_forms(row.get("spoken", "")), app_forms(row.get("polished", ""))
    return (
        clean,
        spoken if spoken and good_spoken(clean, spoken) else None,
        polished if polished and good_polished(clean, polished) else None,
    )


def read_messages(paths):
    """Teacher rows, without the ones the proofreading step rejected."""
    return [row for path in paths for row in read_jsonl(path) if row.get("clean")]
