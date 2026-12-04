# Offline AI marking in Brain O' Clock: feasibility report

4 December 2026. Nothing in this report has been implemented.

## 1. The short answer

- **Running a small AI model fully offline inside the app is technically possible**, using Google's
  LiteRT-LM runtime through a maintained Flutter plugin.
- **It is not the practical way to fix marking on the phones our students actually use.** The models
  small enough to fit (300 to 550 MB download, about 1 GB of memory while running) are too heavy for
  3 to 4 GB budget phones, too slow to use in an alarm, and not reliable enough on medical wording to
  be trusted with a right/wrong verdict.
- **The marking problem itself can be solved offline, more accurately and at almost no cost**, by using
  a large AI model once per question when the question is written, not on the phone each time it is
  answered. The phone keeps doing what it already does, with better data.
- **Recommendation:** do that first (two to three weeks of work). Treat an on-device model as a later,
  optional download for capable phones, in practice mode only, and only if a measured trial shows it
  adds something.

## 2. What the app does today

This matters because the app is not starting from zero.

- Typed answers are **already marked on the phone with no internet**, by `lib/services/answer_grader.dart`
  (about 1,200 lines of Dart). It handles case, accents, Greek letters, Roman numerals, hyphens and
  spacing, British and American spellings, one or two typos depending on word length, multi-part
  answers, "X or Y", and a list of look-alike terms it refuses to confuse (hyper/hypo,
  prednisone/prednisolone, agonist/antagonist and about 80 more).
- Synonyms and abbreviations come from each question's **`alt_answers`** list.
- Long answers are marked offline against **`key_points`**: each point has a list of accepted
  wordings, and the score is the number of points found, capped at the question's marks. That is
  partial credit, and it already works without a network.
- When online, paying users can also have an answer checked by the server AI (`/v1/ai/grade`).

So the engine exists. What it lacks is knowledge: it only accepts wordings somebody listed.

### The screenshot

"bpg" was marked wrong for "Benzathine penicillin G". The grader did what it was told: that question
has an empty `alt_answers` list. The two pharmacology questions with the same answer are also missing
it. This is a data gap, not a missing AI.

### What real wrong answers look like

From the live log, the 25 most recent typed answers marked wrong (short-answer questions):

| Stored answer | Student typed | Fair verdict |
|---|---|---|
| Vitamin K | K | Should be accepted |
| Zero-order | zero / Zero kinetics | Should be accepted |
| Rifampicin | rimfapicin | Should be accepted (heavy typo) |
| Hypokalaemia | K+ / potassium | Correctly wrong: names the ion, not the direction |
| Increased | reduced | Correctly wrong |
| Glucuronidation | methylation | Correctly wrong |
| Amphotericin B | polymixin b | Correctly wrong |
| (several) | "f", "d", "not sure" | Guesses to get past the alarm |

Roughly 4 of 25 were unfair. Each of those four is fixed by a better list of accepted wordings or a
slightly looser typo rule. None needs a model that "understands meaning". The sample is small, but it
is the only real evidence we have and it points the same way as the screenshot.

Scale: the bank has 121 typed short-answer questions and 851 long-answer questions (plus 2,920
multiple choice, which need no marking intelligence).

## 3. The phones we have to support

From the installs recorded so far (about 30 phones):

- Tecno Spark and Pop models, Infinix Hot, itel A70, Redmi 12 and 13 series, Samsung Galaxy A07, A12,
  A15, A16, A25, A36, Oppo A-series, one OnePlus 8 Pro, one Pixel 8.
- Android 11 to 17.
- Mostly entry-level and mid-range. To my knowledge these are typically 4 GB RAM (some 3, some 6 to 8)
  with MediaTek Helio G8x/G99 or Unisoc T606-class processors. I have not measured this on the phones
  themselves; it should be confirmed (see roadmap, step 0).

Two properties of these phones drive everything below: **little free memory**, and makers that
**kill background apps aggressively**. An alarm app that suddenly holds 1 GB of memory is a prime
candidate to be killed, which is the one thing this app must never let happen.

## 4. Ways to get "marking by meaning", compared

| | A. Smarter data, same grader | B. Embedding model on the phone | C. Small chat model on the phone | D. Gemini Nano (built into Android) |
|---|---|---|---|---|
| How it works | A large AI model writes the accepted wordings and key points for each question once, at authoring time. The phone matches against them. | A small model turns the answer and the model answer into numbers and measures how close they are. | A small language model reads question, model answer and student answer and gives a verdict. | Same as C, but using the model some phones ship with. |
| Extra download | None | 25 to 200 MB | 300 to 550 MB | None |
| Memory while marking | Negligible | 100 to 200 MB | About 1 GB or more | Managed by Android |
| Time to mark | Instant | Under a second, after loading | Several seconds on budget phones, plus loading | A few seconds |
| Works on all our phones | Yes | Most | Only the stronger ones | Almost none |
| Safe in an alarm | Yes | No (load time) | No | No |
| Handles synonyms and abbreviations | Yes, the ones listed | Partly | Often | Often |
| Refuses wrong-but-similar answers | Yes | **No** | Not reliably | Fairly well |
| Partial credit | Yes (key points) | Weak | Possible, inconsistent | Possible |
| Running cost | A few dollars once per batch of questions | None | None, plus hosting the model file | None |
| Effort | Small | Medium | Large | Medium, for very few users |

### Why B (embeddings) is the wrong tool for medical marking

Embedding models measure whether two phrases are *about the same thing*, not whether one is a
correct answer to the other. "Hypokalaemia" and "hyperkalaemia" are almost identical to such a
model. So are "prednisone" and "prednisolone", "agonist" and "antagonist", "increased" and
"decreased". The student who typed "potassium" for "hypokalaemia" would likely be marked right.
The app's current grader goes out of its way to block exactly these confusions. An embedding model
would undo that. Published work does show embedding similarity doing as well as mid-sized language
models on general short-answer benchmarks, but those benchmarks do not punish opposite-meaning
medical terms the way an exam does.

It could have a narrow use as a "this might be right, ask the student" signal, never as the verdict.

### Why C (a small chat model) is feasible but not practical yet

Candidate models and what is published about them:

| Model | Download | Memory | Speed on a flagship phone | Licence |
|---|---|---|---|---|
| Gemma 3 270M | about 300 MB (8-bit); smaller 4-bit builds exist | not published for phones; a few hundred MB expected | not published | Gemma terms (commercial use allowed, with conditions) |
| Gemma 3 1B (4-bit) | 529 MB | about 1 GB; Google recommends a 4 GB phone at minimum | 33 to 55 words-pieces a second on Galaxy S24/S25 Ultra | Gemma terms |
| Qwen3 0.6B, SmolLM2 360M | 300 to 500 MB | similar to the above | not published for our class of phone | Apache 2.0 |
| Gemma 3n E2B and larger | 3 GB or more | 2 to 3 GB | fine on flagships | Gemma terms |

What that means on our phones:

- **Speed.** The published figures are from phones costing ten times what a Tecno Spark costs.
  On a Helio G85 or Unisoc T606 I would expect several times slower: my estimate is 5 to 12 seconds
  per answer for the 1B model, after a first load of several seconds. That estimate must be measured,
  not trusted. Graphics-chip acceleration is unreliable on these chipsets, so plan for processor only.
- **Memory.** About 1 GB on a 4 GB phone that is already running WhatsApp and the alarm service. This
  is the biggest risk to the alarm itself.
- **Compatibility.** The LiteRT-LM route needs Android 11 or newer and a 64-bit system. Our phones are
  all Android 11+, but some budget "Go edition" phones run a 32-bit system on a 64-bit chip; those
  would be excluded. Unknown how many of ours, needs checking.
- **Download size.** The whole app is 65 MB and that already costs students data. A 300 to 550 MB
  model is five to eight times the app.
- **Accuracy.** Models this small make confident mistakes on fine medical distinctions and can be
  talked into agreeing ("is 'potassium' an acceptable answer for hypokalaemia?" often gets a yes).
  A 270M model is designed to be fine-tuned for one narrow job, which would mean building a training
  set of marked medical answers first. Nobody has published accuracy for medical short-answer marking
  at this size; we would have to measure it ourselves before trusting it.
- **Battery** is not the problem. Google reports 0.75% of a Pixel 9 Pro battery for 25 conversations
  with the 270M model; marking a few answers is small next to that.

### Why D (Gemini Nano) does not help

It is free, private and needs no download, but Google only enables it on recent flagship phones
(Pixel 9 and 10, Galaxy S24 and S25, high-end Xiaomi, Vivo and similar). Among our installs that is
at most the single Pixel 8, and possibly not even that.

## 5. Recommended architecture

Keep the verdict deterministic and on the phone. Put the intelligence where it is cheap and can be
checked: at authoring time, on the server.

```
  AUTHORING (online, once per question)            PHONE (offline, every answer)
  -----------------------------------              ------------------------------
  Question + model answer                          Student's typed answer
          |                                                  |
  Large AI model proposes:                          Existing grader (answer_grader.dart)
   - accepted wordings, abbreviations                + abbreviation rule
   - common wrong answers to refuse                  + refuse-list
   - key points for partial credit                           |
          |                                          Right / partly right / wrong
  Admin reviews (drafts, as now)                             |
          |                                          "I think I was right" button
  Saved in the question, synced to phones  <------  disputed answers sync when online
```

The pieces:

1. **Fill in the accepted wordings for every typed question** (121 today) with a large model, reviewed
   on the admin site. Add the same pass to the import step so new questions arrive with them. Do the
   same for key-point wordings on the 851 long-answer questions, which is where "partial credit by
   meaning" really lives.
2. **Abbreviation rule in the grader.** Accept the initials of a multi-word answer when the student
   types three or more letters that match them exactly ("bpg", "aml", "dic"). Never for two letters,
   never when a look-alike rule objects.
3. **A refuse-list per question** (`reject_answers`): near misses that must stay wrong, such as
   "potassium" for hypokalaemia. This lets the accepted list grow without becoming sloppy.
4. **"I think I was right" button** on the result screen (practice only, never mid-alarm). It stores
   the disputed answer; when the phone is next online it is sent up. The admin sees the most disputed
   questions and adds a wording with one tap. Every student then benefits, offline. This is the part
   that keeps improving without anyone retraining anything.
5. **Online second opinion, where it already exists.** When a paying user is online, a "wrong" typed
   answer can be re-checked by the server AI that is already there. Offline, the deterministic
   verdict stands.

Privacy: nothing new leaves the phone except disputed answers, which are the same kind of data the
app already syncs as attempt history. Authoring sends only question text to the AI provider, never
student data.

### If an on-device model is added later

- Practice mode only. Never in an alarm, never loaded while an alarm is scheduled within the hour.
- An optional "Offline AI pack" the student chooses to download, on Wi-Fi, with the size shown first.
  Not bundled in the app.
- Offered only on phones that pass a check: Android 11+, 64-bit, 6 GB RAM or more.
- Used as an adviser, not a judge: it can upgrade a "wrong" to "probably right, counted", or explain
  the mistake. It can never turn a deterministic "right" into "wrong".
- Flutter side: the `flutter_edge_ai` plugin (the maintained successor to `flutter_gemma`, MIT
  licence, updated within the last week) with its LiteRT-LM engine. Run it in a separate isolate
  behind a small `LocalMarker` interface, so the rest of the app does not care whether it is there.
- Distribution: host the model file as a GitHub Release asset (free, same approach as the install
  files), download with resume, verify a SHA-256 checksum, store in the app's private folder, delete
  from Settings. The Gemma licence allows redistribution if its terms are passed on; Apache-licensed
  models (Qwen, SmolLM) are simpler.

## 6. Effort

| Work | Size | Notes |
|---|---|---|
| Accepted wordings and key points for existing questions | Small | Mostly a script and review time; costs a few dollars of AI use |
| Abbreviation rule and refuse-list in the grader, with tests | Small | Pure Dart, well covered by existing tests |
| "I think I was right" button, sync, admin list | Medium | One table, one screen change, one admin page |
| Import step generates wordings for new questions | Small | Extends the current loader |
| Measured trial of an on-device model on real budget phones | Medium | Needs Victor's phones and a throwaway test build |
| Shipping an on-device model properly | Large | Download manager, device gating, memory safety around alarms, a marked test set, ongoing model updates |

## 7. Limits to be honest about

- Approach A only accepts what has been listed or learned. A genuinely novel correct phrasing is
  marked wrong the first time, until someone disputes it. For one-word and one-line answers that is
  rare; for long answers it will happen more.
- AI-proposed wordings can be wrong. They go through review, and the refuse-list exists for this.
- I could not test any model on a real budget phone from here. Every speed and memory figure for our
  class of phone in this report is an estimate from published flagship numbers.
- Several vendor pages could not be opened from this environment, so some model figures come from
  search summaries of those pages, not the pages themselves. They are marked "not published" where I
  could not confirm them.
- This area changes quickly. Model sizes and phone support will be different in six months, which is
  another reason not to build the app around one model now.

## 8. Roadmap

**Step 0: measure first (2 to 3 days).** Add RAM size and 32/64-bit to the anonymous install ping, so
we know what the phones really are. Build a test set from the logged typed answers: stored answer,
what the student typed, and a human verdict. This becomes the yardstick for everything after.

**Step 1: fix the data (about 1 week).** Generate and review accepted wordings and refuse-lists for
the 121 typed questions and key-point wordings for long answers. No app release needed; it reaches
every phone on the next sync. The "bpg" case is fixed here.

**Step 2: grader rules (about 1 week, next app release).** Abbreviation rule, refuse-list support,
slightly more forgiving typos on long drug names, all run against the Step 0 test set to prove fewer
unfair "wrong" verdicts and no new false "right" ones.

**Step 3: learning loop (1 to 2 weeks).** "I think I was right" button, dispute sync, admin review
page.

**Step 4: decide on on-device AI (trial, 1 week).** A throwaway build with Gemma 3 270M and 1B on
three real phones (a 4 GB Tecno or itel, a mid-range Samsung or Redmi, a strong phone). Record load
time, seconds per answer, memory, whether a scheduled alarm survives, and accuracy on the test set.
Go ahead only if, on the mid-range phone, it marks in under 3 seconds, stays under about 700 MB,
never disturbs an alarm, and gets at least 9 in 10 of the test set right with no false "right" on the
look-alike cases.

**Step 5: only if Step 4 passes.** Ship the optional Offline AI pack as described in section 5.

## Sources

- Google: Gemma 3 on mobile and web with Google AI Edge — https://developers.googleblog.com/en/gemma-3-on-mobile-and-web-with-google-ai-edge/
- Google: LiteRT-LM overview — https://developers.google.com/edge/litert-lm/overview
- Google: Introducing Gemma 3 270M — https://developers.googleblog.com/en/introducing-gemma-3-270m/
- Hugging Face: litert-community/Gemma3-1B-IT — https://huggingface.co/litert-community/Gemma3-1B-IT
- Google: Introducing EmbeddingGemma — https://developers.googleblog.com/en/introducing-embeddinggemma/
- pub.dev: flutter_edge_ai — https://pub.dev/packages/flutter_edge_ai
- pub.dev: flutter_gemma (discontinued, moved to flutter_edge_ai) — https://pub.dev/packages/flutter_gemma
- Android: Gemini Nano and AICore — https://developer.android.com/ai/gemini-nano
- Google: ML Kit GenAI APIs — https://developers.google.com/ml-kit/genai
- ASAG2024: A Combined Benchmark for Short Answer Grading — https://arxiv.org/pdf/2409.18596
- Short answer grading with sentence similarity and a few given grades (EDM 2025) — https://educationaldatamining.org/EDM2025/proceedings/2025.EDM.short-papers.124/
