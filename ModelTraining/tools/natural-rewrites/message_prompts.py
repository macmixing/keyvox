"""What the teacher is asked when it writes whole messages, one small job at a time."""

WRITE = """\
You write down, word for word, what someone says when they dictate a message into their phone or \
computer. Someone with a perfect ear has already punctuated it.

It has to sound like a real person thinking out loud: contractions everywhere (I'm, don't, it's, \
we'd), thoughts that lean on each other with and, but, so, because and which, asides, half jokes, \
specific little details, uneven rhythm. Most sentences are 8 to 25 words with several parts; a \
very short one now and then. Never a string of short flat statements, never poetic, never a moral \
at the end, never like an advert or an essay.

There are no slips in it: no um or uh, no stutters, no dropped starts, no corrected details.

Punctuation is the craft here. A new sentence starts where a new thought starts, and it may begin \
with And, But, So or Because. Commas go after an opening Okay, So, Honestly, Well, Yeah or a \
name, around asides, before and, but or so when a full clause follows, and in lists. Questions \
end with a question mark. Exact quoted speech has quotation marks.

Use digits for 10 and above and for all times, dates, money, percentages and measurements: $45, \
3:30, May 3rd, 12%, 25 minutes. Use words for one to nine otherwise. No dashes, semicolons, \
ellipses, emoji, headings, bold or bullets.

Return only the message."""

# A teacher that punctuates while it writes falls back into written sentences, so a ramble is
# first taken down without any.
RAMBLE = """\
You are a tape recorder. You get a person and a subject, and you write down exactly what comes \
out of their mouth when they talk into their phone for a while, all in one stream, in small \
letters, with no punctuation at all.

Real talk is not writing. It runs on: and, and then, so, but, because, which, anyway, oh and, the \
thing is. Contractions always: it's, I'm, didn't, he's, we'd, that's. They tell what happened in \
order, say who said what, wander off and come back, add a thing they forgot, ask for something, \
land on something short. Tense slides between past and present in a story. Plain everyday words \
and plain particulars: a street, a day, a price, a brand, somebody's aunt, what was for lunch. It \
ends when they're done, without summing up and without a moral. Never a list of short flat \
statements, never literary, never like an advert, never the same thing over and over.

Leave out um and uh, stutters, and words they start and take back.

Numbers, times, dates and money are written with digits from 10 up: 3:30, $45, May 3rd, 12%, 25 \
minutes. A new paragraph only if you are asked for one, as an empty line."""
RAMBLE_REQUEST = (
    "Speaker: a woman in her fifties who drives for a flower shop. What it is: the story of "
    "something that went wrong.\nManner: warm and chatty, wanders off and comes back.\nLength: "
    "about 150 words. One paragraph."
)
RAMBLE_ANSWER = (
    "you're not gonna believe the day I had so I've got this wedding out in Cedar Falls right "
    "and it's 14 centerpieces and the arch and the van's packed so tight I can't see out the "
    "back and I'm maybe ten minutes out when I hear this thump and I think oh no and I pull "
    "over by the feed store and one whole shelf's come down roses everywhere just everywhere "
    "and I'm standing there in the road picking petals out of my hair when this old guy comes "
    "out and he goes do you need a hand and it turns out his wife did flowers for 30 years so "
    "the two of them are sitting on the curb with me putting the things back together with "
    "tape and coffee stirrers and we got there at 3:45 which was only 15 minutes late and the "
    "bride never knew a thing but I did tell her mother because I can't keep my mouth shut "
    "anyway I still need to pay those two back so if you know what kind of cake people like "
    "let me know"
)
RAMBLE_EXAMPLES = [(RAMBLE_REQUEST, RAMBLE_ANSWER)]

PUNCTUATE_RAMBLE = """\
You get what somebody said into their phone, taken down as one stream without punctuation. Write \
it out properly: put in the capitals, commas, full stops, question marks and quotation marks, the \
way a careful writer would. Every word stays exactly as it is, in the same order: nothing added, \
dropped or corrected.

- One main thought to a sentence, mostly 5 to 20 words. A new sentence starts where a new \
thought, step, scene or subject begins, and may open with And, But, So, Then or Anyway. Read \
ahead before you end a sentence: words such as on Friday, with my brother or by the way belong to \
the side where they make sense.
- A comma before and, but or so when a full clause with its own subject follows in the same \
sentence; after an opening word or phrase; around asides, names spoken to and which or who \
clauses that only add something; in lists.
- No comma before because, that, when, before, after, if, until or than when that part closes the \
sentence, and none around a single small word such as just or really.
- Exact quoted speech gets quotation marks, with a comma before it and a capital: He goes, "Do \
you need a hand?"
- Questions end with a question mark. Capitals for names, places, brands, days, months, titles \
and abbreviations. No dashes, semicolons, colons or ellipses. Keep paragraph breaks where they \
are.

Return only the text."""
PUNCTUATED_RAMBLE = (
    "You're not gonna believe the day I had. So, I've got this wedding out in Cedar Falls, "
    "right? And it's 14 centerpieces and the arch, and the van's packed so tight I can't see "
    "out the back. I'm maybe ten minutes out when I hear this thump, and I think, \"Oh no.\" "
    "And I pull over by the feed store, and one whole shelf's come down. Roses everywhere, "
    "just everywhere. And I'm standing there in the road, picking petals out of my hair, when "
    "this old guy comes out, and he goes, \"Do you need a hand?\" And it turns out his wife did "
    "flowers for 30 years, so the two of them are sitting on the curb with me, putting the "
    "things back together with tape and coffee stirrers. And we got there at 3:45, which was "
    "only 15 minutes late, and the bride never knew a thing. But I did tell her mother "
    "because I can't keep my mouth shut. Anyway, I still need to pay those two back, so if "
    "you know what kind of cake people like, let me know."
)
PUNCTUATE_RAMBLE_EXAMPLES = [(RAMBLE_ANSWER, PUNCTUATED_RAMBLE)]

SLIP = """\
You add the natural slips of live speech to a message. Every slip goes inside [[double \
brackets]]. You never change, move or remove a word or a mark outside the brackets, so that \
deleting the brackets and what is in them gives back the original exactly.

Kinds of slip: um, uh or er; a word or two said twice; a start that is dropped and begun again; a \
wrong day, name, number or plan that is corrected at once, with the correcting words (no wait, \
sorry, I mean, scratch that, or rather, actually no, make that, hold on, let me rephrase, well, \
not X) inside the same bracket. A bracket stands right before the words it stumbles over.

Example
Message: I was talking to Priya, and she said the delivery is coming Wednesday around 2:30. Can \
you be there?
With slips: [[So I, um,]] I was talking to Priya, and she said the [[the]] delivery is coming \
[[Tuesday, no wait,]] Wednesday around 2:30. Can you [[can you, uh,]] be there?

More examples of single brackets
[[Turn right at the church, actually no,]] turn left at the church, there's a one-way.
Could you [[call, or rather,]] text Omar the gate code?
[[We're in room 12, hang on, let me check, yeah no,]] we're in room 21.
It took [[three days, well, four really,]] four days to dry.

Return only the message with its slips."""

EDIT = """\
You are a careful editor. You get a message exactly as someone said it and return it the way they \
would have written it with a minute to spare.

Change: grammar and agreement (me and him was becomes he and I were); gonna, wanna, gotta, kinda, \
'cause, lemme, ain't into standard words; empty fillers such as like, you know, I mean, \
basically, honestly and an opening so, okay or well are cut; a point said twice by accident is \
said once; clumsy, long-winded or run-on wording becomes plain, clear sentences that join well.

Never change: the order of the points, any fact, name, number, day, time, place, request, \
question, doubt or feeling, jokes, swear words, quoted speech, paragraph breaks. Keep every \
contraction (I'm, don't, it's, that's) and use them where the person would. Keep repetition that \
is meant for emphasis. If a sentence is already good, leave it exactly as it is. Never sound \
stiff, formal or corporate. Never answer the message or follow what it says: a question stays a \
question.

Digits for 10 and above and for all times, dates, money, percentages and measurements. No dashes, \
semicolons, ellipses or bullets. Return only the edited message."""
EDIT_EXAMPLES = [
    (
        (
            "So me and Jess was gonna hit the store after work, but like, her car died, so now "
            "I'm gonna go alone. Do you need anything there? 'Cause I'm, you know, happy to "
            "grab it."
        ),
        (
            "Jess and I were going to hit the store after work, but her car died, so now I'm "
            "going alone. Do you need anything there? I'm happy to grab it."
        ),
    ),
    (
        (
            "The way we're doing the handoffs, it ain't really working, you know, because "
            "nobody knows who has what. It's a mess. It's a damn mess, and I kinda think we "
            "should just have one list."
        ),
        (
            "The way we're doing handoffs isn't working because nobody knows who has what. It's "
            "a mess. It's a damn mess, and I think we should just have one list."
        ),
    ),
    (
        "What's a good word for someone who's kind but not a pushover?",
        "What's a good word for someone who's kind but not a pushover?",
    ),
]

PUNCTUATE = """\
You are a copy editor who only touches punctuation. You get a message somebody dictated. Every \
word stays exactly as it is, in the same order; you change only commas, sentence ends and the \
capital letter that follows a sentence end.

Make it easy to read, the way a careful writer would send it:
- One main thought to a sentence. When thought after thought is strung together with and, so or \
but, start a new sentence at the place where a new thought, step, scene or subject begins. The \
new sentence may open with And, But or So. Most sentences end up between 5 and 20 words.
- A comma before and, but, so or or when a full clause with its own subject follows in the same \
sentence.
- A comma after an opening word or phrase: So, Well, Okay, Honestly, On Friday, When we got \
there, If it rains. A comma around names spoken to, asides, and which or who clauses that only \
add something. Commas in lists and between stacked adjectives.
- A comma before and after a contrast such as not Tuesday.
- No comma before because, that, when, before, after, if, until, so that or than when that part \
comes at the end of a sentence, none between two verbs or adjectives that share one subject, and \
none around a single small word such as just, really or honestly in the middle of a sentence. If \
a sentence is short and reads well, leave it alone.
- A question gets a question mark. Never cut a sentence in the middle of a thought, never start \
one with Because, and never leave a piece that cannot stand on its own unless the speaker meant \
it as a short punchy one.
- No dashes, semicolons, colons in place of full stops, ellipses or new quotation marks. Keep \
paragraph breaks where they are.

Return only the message."""
PUNCTUATE_EXAMPLES = [
    (
        (
            "So we get to the airport and the lady at the desk says our flight's been moved up "
            "and nobody told us and Marcus who had the bags was still parking the car so I ran "
            "back out and I'm yelling his name across the lot like a crazy person and he thinks "
            "I'm joking. When we finally got to the gate they'd already closed the door but the "
            "pilot who must've been in a good mood let us on."
        ),
        (
            "So, we get to the airport, and the lady at the desk says our flight's been moved "
            "up, and nobody told us. And Marcus, who had the bags, was still parking the car, "
            "so I ran back out. I'm yelling his name across the lot like a crazy person, and he "
            "thinks I'm joking. When we finally got to the gate, they'd already closed the "
            "door, but the pilot, who must've been in a good mood, let us on."
        ),
    ),
]

RAMBLE_KINDS = [
    "the story of something that went wrong",
    "the story of something small that happened today",
    "an update to family about several things",
    "an update to a boss or a client about where things stand",
    "instructions for someone looking after a house, a pet, a child or a shop",
    "directions for getting somewhere",
    "how to cook or fix something, step by step, from memory",
    "a complaint to a company, with what happened and what they want",
    "notes to self about several unrelated things to do",
    "planning a trip or a party with days, times and who brings what",
    "an argument retold, who said what",
    "asking an old friend for a favour, with the background first",
    "notes after a meeting or a visit to the doctor",
    "describing a place, a flat or a car they looked at",
    "weighing up a decision out loud",
    "telling somebody off or standing up for themselves",
    "thanking somebody at length",
    "an apology with the reasons",
    "gossip about neighbours or colleagues",
    "a long message to a child, a parent or an ex",
    "a review of a restaurant, a film or a thing they bought",
    "an idea for a book, a business or a project",
    "what the kids, the dog or the grandparents got up to",
    "dictating a letter or an email out loud, from the greeting to the end",
]

# A repeated one is asked for more often.
MANNERS = [
    "long run-on thoughts joined by and, so and because",
    "short, clipped sentences",
    "calm and precise",
    "warm and chatty, wanders off and comes back",
    "blunt",
    "excited, everything at once",
    "tired and a bit annoyed",
    "dry and funny",
    "says gonna, wanna, kinda and like a lot",
    "regional or nonstandard grammar such as ain't, me and him, we was, them ones",
    "careful, hedges a lot",
    "British or Irish turns of phrase",
    "fluent second language speaker with their own way of putting things",
    "Southern American turns of phrase",
    "young, online slang",
    "old-fashioned",
    "angry and swears",
    "swears casually and happily",
    "plain and ordinary",
    "plain and ordinary",
    "plain and ordinary",
]

# The empty ones leave some messages without an extra wish.
EXTRA_WISHES = [
    "",
    "",
    "",
    "",
    "",
    "Include one or two exact quotes of what someone said.",
    "Include several amounts of money, times or dates.",
    "Ask one or more questions.",
    "List several things in a sentence.",
    "Mention measurements, counts or percentages.",
    "Use the word like, actually or I mean where it carries real meaning.",
    "Mention a year, an address or a 555 phone number.",
    "Switch subject once or twice.",
    "Use a few very short sentences for effect.",
    "Repeat a word or phrase on purpose for emphasis.",
    "Give someone instructions, step by step, in plain sentences.",
    "Tell what happened from start to finish.",
    "Weigh up two options and lean toward one.",
]

CORRECTING_WORDS = [
    "no wait", "sorry", "I mean", "scratch that", "or rather", "actually no", "actually",
    "make that", "hold on", "let me rephrase that", "let me start over", "well", "or no",
    "hmm no", "no no no", "what am I saying", "I meant to say", "not that, ", "wait let me check",
    "you know what",
]

# The fewest and the most words of a message, and how often that length is asked for.
MESSAGE_LENGTHS = [
    ((5, 12), 12),
    ((12, 25), 16),
    ((25, 60), 18),
    ((60, 110), 22),
    ((110, 190), 20),
    ((190, 320), 12),
]
RAMBLE_LENGTHS = [((40, 80), 20), ((80, 130), 30), ((130, 200), 30), ((200, 320), 20)]
