"""Recognizer-style damage applied to a finished text.

Only punctuation, casing, number form and disfluencies change. The words of the message stay.
Every random draw is kept in a fixed order, so a seed always damages a text the same way.
"""
import random
import re
from collections import Counter

ONES = (
    "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen "
    "fifteen sixteen seventeen eighteen nineteen"
).split()
# The first two entries only fill the places of 0 and 10.
TENS = "x x twenty thirty forty fifty sixty seventy eighty ninety".split()
IRREGULAR_ORDINALS = {
    1: "first", 2: "second", 3: "third", 5: "fifth", 8: "eighth", 9: "ninth", 12: "twelfth",
}
MONTHS = (
    "January February March April May June July August September October November December"
).split()
FUNCTION_WORDS = set(
    "the a an and or but so because that which who when while if of to in on at for with from by "
    "as is was were are be been it its this these those my your his her our their we you he she "
    "they do does did have has had can could will would should just about into over then than up "
    "out not no".split()
)
NUMBER_WORDS = set(ONES + TENS + ["hundred", "thousand", "point", "may"])
FILLERS = ["um", "uh", "um", "uh", "er", "hm", "uh"]

# Words the source texts normally write in lowercase. Filled by init_common.
COMMON_WORDS = set()

SENTENCE_END = r"[.!?:]$"


# Numbers as words


def number_words(n):
    if n < 20:
        return ONES[n]
    if n < 100:
        return TENS[n // 10] + ("" if n % 10 == 0 else " " + ONES[n % 10])
    if n < 1000:
        rest = "" if n % 100 == 0 else " " + number_words(n % 100)
        return ONES[n // 100] + " hundred" + rest
    if n < 1000000:
        rest = "" if n % 1000 == 0 else " " + number_words(n % 1000)
        return number_words(n // 1000) + " thousand" + rest
    return str(n)


def ordinal_words(n):
    if n in IRREGULAR_ORDINALS:
        return IRREGULAR_ORDINALS[n]
    if n < 20:
        return ONES[n] + "th"
    if n % 10 == 0:
        return TENS[n // 10][:-1] + "ieth"
    return TENS[n // 10] + " " + ordinal_words(n % 10)


def year_words(n):
    century, rest = divmod(n, 100)
    if 2000 <= n < 2010:
        return "two thousand" + ("" if n == 2000 else " " + ONES[n - 2000])
    if rest == 0:
        return number_words(century) + " hundred"
    return number_words(century) + " " + ("oh " + ONES[rest] if rest < 10 else number_words(rest))


def digit_words(digits, zero):
    return " ".join(zero if digit == "0" else ONES[int(digit)] for digit in digits)


def amount(text):
    return int(text.replace(",", ""))


def spell(text, rng, probability):
    """Writes numbers the way they are said, each one with the given probability."""

    def sometimes(replacement):
        def replace(match):
            return replacement(match) if rng.random() < probability else match.group(0)

        return replace

    def phone_number(match):
        return digit_words(re.sub(r"\D", "", match[0]), rng.choice(["oh", "oh", "zero"]))

    def decimal_below_one(match):
        return rng.choice(["", "zero "]) + "point " + digit_words(match[1], "oh")

    def decimal_or_version(match):
        patch = " point " + ONES[int(match[3])] if match[3] else ""
        return number_words(int(match[1])) + " point " + digit_words(match[2], "oh") + patch

    def large_dollars(match):
        whole, _, fraction = match[1].partition(".")
        spoken = number_words(int(whole))
        if fraction:
            spoken += " point " + ONES[int(fraction)]
        return spoken + " " + match[2] + " dollars"

    def pounds(match):
        spoken = number_words(amount(match[1])) + " pounds"
        rng.choice([0, 1])  # Unused, but it keeps later draws in the same order.
        return spoken

    def seat(match):
        letter = match[2] if rng.random() < 0.5 else match[2].lower()
        return number_words(int(match[1])) + " " + letter

    def clipped_dollars(match):
        """Amounts said without "hundred", such as "twelve fifty"."""
        n = amount(match[1])
        hundreds, rest = divmod(n, 100)
        if 1100 <= n <= 9900 and rest >= 10 and hundreds % 10:
            spoken = number_words(hundreds) + " " + number_words(rest)
            return spoken + (" dollars" if rng.random() < 0.4 else "")
        if 110 <= n < 1000 and rest >= 10:
            spoken = ONES[hundreds] + " " + number_words(rest)
            return spoken + (" dollars" if rng.random() < 0.5 else "")
        return match[0]

    def dollars_and_cents(match):
        whole, cents = number_words(amount(match[1])), number_words(int(match[2]))
        if rng.random() < 0.5:
            return f"{whole} dollars and {cents} cents"
        return f"{whole} {cents}" if int(match[2]) > 9 else match[0]

    def dollars(match):
        n = amount(match[1])
        return number_words(n) + (" dollar" if n == 1 else " dollars")

    def clock_time(match):
        hour, minutes = number_words(int(match[1])), match[2]
        if minutes == "00":
            return hour + " o'clock"
        if minutes[0] == "0":
            return hour + " oh " + ONES[int(minutes)]
        return hour + " " + number_words(int(minutes))

    def decimal_percent(match):
        fraction = " ".join(ONES[int(digit)] for digit in match[2])
        return number_words(int(match[1])) + " point " + fraction + " percent"

    dollar_amount = r"\$(\d(?:[\d,]*\d)?)(?![\d.,]*\d)(?! ?(?:million|billion|k\b))"

    text = re.sub(
        r"\b(\d{3})-(\d{3})-(\d{4})\b|\b(\d{3})-(\d{4})\b", sometimes(phone_number), text
    )
    text = re.sub(r"\b0\.(\d+)\b(?!%)", sometimes(decimal_below_one), text)
    text = re.sub(
        r"(?<=[ (])(?<![$.])(\d{1,2})\.(\d{1,2})(?:\.(\d))?\b(?![\d%.]*\d)(?!%)",
        sometimes(decimal_or_version),
        text,
    )
    text = re.sub(r"\$(\d+(?:\.\d)?) (million|billion)\b", sometimes(large_dollars), text)
    text = re.sub(r"£(\d(?:[\d,]*\d)?)(?![\d.,]*\d)", sometimes(pounds), text)
    text = re.sub(
        r"\b([A-Z]{1,3})(\d{2,4})\b",
        sometimes(lambda match: match[1] + " " + digit_words(match[2], "oh")),
        text,
    )
    text = re.sub(r"\b(\d{1,2})([A-F])\b", sometimes(seat), text)
    if rng.random() < 0.35:
        text = re.sub(dollar_amount, sometimes(clipped_dollars), text)
    text = re.sub(r"\$(\d[\d,]*)\.(\d\d)\b", sometimes(dollars_and_cents), text)
    text = re.sub(dollar_amount, sometimes(dollars), text)
    text = re.sub(r"\b(\d{1,2}):(\d\d)\b", sometimes(clock_time), text)
    text = re.sub(r"\b(\d+)\.(\d+)%", sometimes(decimal_percent), text)
    text = re.sub(
        r"(?<![\d.,])(\d[\d,]*)%",
        sometimes(lambda match: number_words(amount(match[1])) + " percent"),
        text,
    )
    text = re.sub(
        r"\b(" + "|".join(MONTHS) + r") (\d{1,2})(?:st|nd|rd|th)\b",
        sometimes(lambda match: match[1] + " " + ordinal_words(int(match[2]))),
        text,
    )
    text = re.sub(
        r"\b(1[89]\d\d|20[0-4]\d)\b(?! [A-Z][a-z]+ (?:Street|Avenue|Road|Drive|Lane))",
        sometimes(lambda match: year_words(int(match[1]))),
        text,
    )
    return re.sub(
        r"(?<![\w.,$£:/@#-])(\d{1,3}(?:,\d{3})+|\d{1,3})(?![\w:%/@-]|[.,]\d|\. )",
        sometimes(lambda match: number_words(amount(match[1]))),
        text,
    )


def loose(text, rng):
    """The ways people say round amounts: a hundred, a thousand, a hundred and five."""
    if rng.random() < 0.45:
        text = re.sub(
            r"(?<!\w)(?<!thousand )(?<!hundred )(?<!and )one (hundred|thousand)\b", r"a \1", text
        )
    if rng.random() < 0.4:
        text = re.sub(
            r"\bhundred (?=(?:" + "|".join(ONES[1:] + TENS[2:]) + r")\b)", "hundred and ", text
        )
    return text


# Words and casing


def split_word(word):
    """The punctuation before a word, the word, and the punctuation after it."""
    match = re.match(r"^(\W*)(.*?)(\W*)$", word, re.S)
    return match[1], match[2], match[3]


def capitalized(word):
    before, body, after = split_word(word)
    return before + body[:1].upper() + body[1:] + after


def lowercased(word):
    before, body, after = split_word(word)
    if body == "I" or body.startswith("I'"):
        return word
    return before + body[:1].lower() + body[1:] + after


def init_common(texts):
    """Learns which words the texts normally write in lowercase."""
    lower, upper = Counter(), Counter()
    for text in texts:
        for word in re.findall(r"[A-Za-z']+", text):
            (lower if word[:1].islower() else upper)[word.lower()] += 1
    COMMON_WORDS.update(w for w in lower if lower[w] >= 2 and lower[w] * 4 >= upper[w])
    COMMON_WORDS.update(FUNCTION_WORDS)


def keeps_capital(body):
    """Whether a word stays capitalized in the middle of a sentence."""
    return (
        body.startswith("I'")
        or body == "I"
        or bool(body[:1].isupper() and body.lower() not in COMMON_WORDS)
    )


# Disfluencies


def disfluency(line, rng, rate):
    """Adds fillers, repeated words and repeated short phrases."""
    words = line.split(" ")
    out = []
    for i, word in enumerate(words):
        before, body, after = split_word(word)
        if body and not re.match(r"^\d+\.$", word):
            draw = rng.random()
            if draw < rate:
                filler = rng.choice(FILLERS)
                style = rng.random()
                comma = "," if style < 0.25 else ""
                if i == 0 or (out and re.search(SENTENCE_END, out[-1])):
                    out.append(capitalized(filler) + comma)
                    if style < 0.8 and not keeps_capital(body):
                        word = lowercased(word)
                else:
                    if style < 0.2 and out and re.search(r"\w$", out[-1]):
                        out[-1] += ","
                    out.append(filler + comma)
            elif (
                draw < rate * 1.5
                and body.lower() in FUNCTION_WORDS | {"i", "i'm", "we're", "it's"}
                and not body[0].isdigit()
            ):
                out.append(before + body + ("," if rng.random() < 0.2 else ""))
                starts_sentence = i == 0 or (len(out) > 1 and re.search(r"[.!?]$", out[-2]))
                word = lowercased(word) if starts_sentence else body + after
            elif draw < rate * 1.75 and 0 < i < len(words) - 3 and body.isalpha() and not after:
                phrase = words[i : i + rng.randint(2, 3)]
                if all(re.match(r"^[A-Za-z']+$", x) for x in phrase):
                    out.extend(phrase)
                    if rng.random() < 0.4:
                        out[-1] += ","
                    if not keeps_capital(body):
                        word = lowercased(word)
        out.append(word)
    return " ".join(out)


# Recognizer punctuation and casing

# For each mode, how often a wrong period is added, a comma is dropped, two sentences are joined,
# a question mark is lost, and a common word is capitalized.
PUNCTUATION_DAMAGE = {
    "ok": (0, 0.05, 0, 0.03, 0.0),
    "light": (0.02, 0.25, 0.12, 0.2, 0.004),
    "runon": (0.0, 0.6, 0.6, 0.35, 0.0),
    "breaks": (0.055, 0.3, 0.12, 0.2, 0.004),
    "mess": (0.05, 0.5, 0.4, 0.4, 0.015),
}
# Marks a word whose sentence was joined to the next one. It never reaches the output.
JOINED = "\0"


def without_punctuation(words):
    """No punctuation and no capitals, except inside numbers, addresses and prices."""
    out = []
    for word in words:
        before, body, after = split_word(word)
        currency = before[-1:] if before[-1:] in ("$", "£") else ""
        kept = body if re.search(r"\d|@|\.\w", body) else body.lower()
        out.append(currency + kept + ("%" if after[:1] == "%" else ""))
    return " ".join(x for x in out if x)


def with_wrong_capitals(words, starts, rng):
    capital_rate = rng.choice([0.05, 0.1, 0.2, 0.35])
    lowercase_rate = rng.choice([0, 0.3, 0.8])
    out = []
    for i, word in enumerate(words):
        body = split_word(word)[1]
        common = body.lower() in COMMON_WORDS
        if body.isalpha() and body.islower() and rng.random() < capital_rate:
            word = capitalized(word)
        elif (
            not starts[i]
            and body.istitle()
            and body != "I"
            and not common
            and rng.random() < lowercase_rate
        ):
            word = lowercased(word)
        elif starts[i] and common and rng.random() < lowercase_rate * 0.5:
            word = lowercased(word)
        if word.endswith(",") and rng.random() < 0.2:
            word = word[:-1]
        out.append(word)
    return " ".join(out)


def without_sentence_ends(words, starts):
    """No punctuation, with the capitals of names left in place."""
    out = []
    for i, word in enumerate(words):
        if starts[i] and i and split_word(word)[1].lower() in COMMON_WORDS:
            word = lowercased(word)
        out.append(re.sub(r"[.,!?;:]+$", "", word))
    return " ".join(out)


def recognizer(line, rng, mode):
    """Punctuates and capitalizes a line the way a speech recognizer might."""
    words = line.split(" ")
    count = len(words)
    starts = [i == 0 or bool(re.search(r"[.!?:][\"']?$", words[i - 1])) for i in range(count)]
    if mode == "bare":
        return without_punctuation(words)
    if mode == "caps":
        return with_wrong_capitals(words, starts, rng)
    if mode == "barecased":
        return without_sentence_ends(words, starts)

    break_rate, comma_rate, join_rate, question_rate, capital_rate = PUNCTUATION_DAMAGE[mode]
    out = []
    for i, word in enumerate(words):
        body, after = split_word(word)[1:]
        if starts[i] and i and out and out[-1].endswith(JOINED):
            out[-1] = out[-1][:-1]
            if body in COMMON_WORDS or body.lower() in COMMON_WORDS:
                word = lowercased(word)
        elif (
            i
            and body.isalpha()
            and body.lower() in COMMON_WORDS
            and body.islower()
            and rng.random() < capital_rate
        ):
            word = capitalized(word)
        elif (
            i
            and mode == "mess"
            and body.istitle()
            and not starts[i]
            and body.lower() not in COMMON_WORDS
            and rng.random() < 0.12
        ):
            word = lowercased(word)

        if i < count - 1:
            if after == "," and rng.random() < comma_rate:
                word, after = word[:-1], ""
            elif (
                after in (".", "?", "!")
                and rng.random() < join_rate
                and not re.match(r"^\d+\.$", word)
            ):
                word, after = word[:-1] + rng.choice(["", "", ","]) + JOINED, ""
            elif after == "?" and rng.random() < question_rate:
                word = word[:-1] + "."
            if (
                after in ("", ",")
                and not word.endswith(JOINED)
                and body
                and not re.search(r"\d$", body)
                and body.lower() not in NUMBER_WORDS
            ):
                next_is_function_word = split_word(words[i + 1])[1].lower() in FUNCTION_WORDS
                likely = next_is_function_word or after == ","
                if rng.random() < break_rate * (2.2 if likely else 0.7):
                    word = (word[:-1] if after == "," else word) + "."
                    if rng.random() < 0.92:
                        words[i + 1] = capitalized(words[i + 1])
        elif after == "?" and rng.random() < question_rate:
            word = word[:-1] + rng.choice([".", ""])
        elif after == "." and rng.random() < 0.12:
            word = word[:-1]
        out.append(word)
    return " ".join(x.rstrip(JOINED) for x in out)


def unwrite(text, rng):
    """Written forms a recognizer often spells the spoken way."""

    def short_year(match):
        if match[0].endswith("s"):
            return match[0]
        if match[1] == "0":
            return "oh " + ONES[int(match[2])]
        return number_words(int(match[1] + match[2]))

    if rng.random() < 0.6:
        text = re.sub(r"\bDr\. (?=[A-Z])", "doctor ", text)
    if rng.random() < 0.25:
        text = re.sub(r"\bMr\. (?=[A-Z])", "mister ", text)
    if rng.random() < 0.6:
        text = re.sub(r"(?<=[a-z])-(?=[a-z])", " ", text)
    if rng.random() < 0.5:
        text = re.sub(r"(?<!\w)'(\d)(\d)s?\b", short_year, text)
    return text


def damage(text, rng, mode, filler_rate, spell_probability):
    """Turns a finished text into what a dictation of it might give back."""
    if mode != "ok":
        text = unwrite(text, rng)
    out = []
    for line in text.split("\n"):
        if not line.strip():
            out.append(line)
            continue
        item = re.match(r"^(\d+\. )(.*)$", line)
        number, body = (item[1], item[2]) if item else ("", line)
        if filler_rate:
            body = disfluency(body, rng, filler_rate)
        body = loose(spell(body, rng, spell_probability), rng)
        line_mode = mode if not item or mode in ("ok", "light") else "light"
        out.append(number + recognizer(body, rng, line_mode))
    return "\n".join(out)


def demo():
    """Prints every mode on a few examples."""
    examples = [
        "It's $19.99 at gate 22C, flight KL605, v3.2, 0.35 acres, $2.5 million, "
        "call 555-0142 or £3,206.",
        "I told Marcus the tile guy wants $1,250 up front, which is ridiculous. "
        "Can you call him before 3:30 on Friday?",
        "She was like, no way, and I was like, yeah, it's true. "
        "We're gonna be there at 7:00, so bring 15 chairs.",
        "The lease ends May 31st, 2025, and I don't want to renew it. "
        "If the rent goes up 4.5%, we'll move to 1152 North Main Street.",
    ]
    lowercase = "way and yeah so if the can she we you tile guy wants don't want bring chairs"
    init_common(examples + [lowercase] * 3)
    rng = random.Random(3)
    for text in examples:
        for mode in ["ok", "light", "runon", "breaks", "mess", "bare", "barecased", "caps"]:
            print(mode.ljust(9), damage(text, rng, mode, 0.06 if mode != "ok" else 0, 0.6))


if __name__ == "__main__":
    demo()
