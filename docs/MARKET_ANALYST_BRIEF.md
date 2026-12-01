# Brain O' Clock: brief for a market and growth analyst

You are being asked to act as the market analyst and growth strategist for a small,
early-stage mobile app called **Brain O' Clock**. Read this whole brief first. It contains
everything known about the product, its users and its numbers as of **1 December 2026**.

The people you are advising are two medical students building this alongside their studies.
They are not marketers and have almost no budget. Write for them in plain language.

---

## 1. What you are asked to produce

A detailed, honest analysis and a ranked plan that answers four questions:

1. **Why are people installing the app and then not using it?** Diagnose the funnel in
   section 6. Say which drop-off matters most and what is most likely causing it.
2. **What would make this app remarkable?** Propose "purple cow" ideas: features or
   positioning so distinctive that students talk about the app without being asked. Ordinary
   feature lists are not wanted. Each idea must fit the constraints in section 9.
3. **How do we keep users?** A retention plan covering day 1, week 1 and month 1, with the
   specific habit loop, triggers and rewards you would build.
4. **How does this make money?** Review pricing, the free/paid boundary, the payment
   funnel and alternative revenue (class or institution deals, exam-season passes, and so on).

### Format of your answer

- Start with a one-page summary: the three things to do first and why.
- Then the full analysis, in the order above.
- For every recommendation give: what it is, why it should work (evidence or a named
  comparable product), effort (small / medium / large for a two-person team), expected effect
  on a named metric, and how to measure it within two weeks.
- Rank recommendations by expected impact divided by effort.
- End with a list of the data you wish you had, so tracking can be added.

### Ground rules

- **Be honest about uncertainty.** The sample is tiny (30 phones). Nothing can be
  "guaranteed"; say what is likely, what is a guess, and what needs a test. The founders
  asked for guarantees; give them the closest truthful thing, which is a set of cheap
  experiments with clear pass/fail numbers.
- Do your own market research where you can (competitors, pricing norms for Kenyan
  students, M-Pesa payment behaviour, exam calendars), and say where each claim comes from.
  Mark anything you could not verify.
- Do not recommend dark patterns, fake scarcity, fake reviews, spam, or anything that
  misleads students. Do not recommend using copyrighted commercial question banks.
- Do not recommend removing the core mechanic (the alarm that needs answers to stop).

---

## 2. The product in one paragraph

Brain O' Clock is an Android alarm clock for medical students. The alarm does not stop until
you answer revision questions correctly, several in a row. You choose the topics for each
alarm, so waking up doubles as spaced revision. Around that core there is a question bank
you can practise from at any time, explanations for every question, an AI tutor, reports of
your accuracy by topic, and a review of the questions you got wrong.

Tagline in use: an alarm that only stops when you answer.

---

## 3. Who it is for

- **Now:** medical students at the University of Nairobi, mainly Level 3 (third year), because
  the only complete unit is Pharmacology.
- **Next:** other years and other Kenyan medical schools, then nursing, pharmacy and clinical
  medicine students, then anyone preparing for a fact-heavy exam.
- Phones are almost all Android, many of them budget models: Xiaomi, Samsung, Tecno, Oppo,
  Infinix, itel, realme. Mobile data is paid for by the megabyte, and the install file is 65 MB.
- Payment habit: M-Pesa (mobile money). Card use is rare among students.
- Timezone: Africa/Nairobi. Academic pressure peaks before CATs (continuous assessment
  tests) and end-of-year exams.

---

## 4. What the app does today (version 1.0.7)

**Alarm**
- Set alarms with repeat days, a ringtone (13 built in, or your own), and the topics to be
  asked from. Topics must be chosen; there is no "all topics" default.
- When it rings, a full-screen quiz appears. A streak of correct answers is required to stop
  it. A wrong answer resets the streak and shows the explanation. Snooze is limited.
- Only questions with a one-tap or one-word answer are used in alarms (multiple choice,
  true/false, short typed answer). Long written questions never appear in an alarm.
- Reliability work: the alarm survives the app being swiped away, the phone restarting and
  app updates. A "Set up alarms" guide walks through the battery and permission settings
  for each phone maker.

**Question bank**
- Units, then sections, then topics. Each topic shows 20 questions to start, with "Load
  more". Search inside a unit. Practise by topic, or revise missed questions.
- Every question has a written explanation. Long-answer questions are marked against key
  points.
- "Dare to answer this?": if someone has not answered anything for 12 hours and has no
  alarm set, the app offers one random question when they open it.

**Other**
- AI tutor ("explain this further") and AI-generated extra questions, for paying users.
- Reports: accuracy overall and by topic, history of alarm and practice sessions.
- Accounts are optional. Progress is backed up and restored on a new phone when signed in.
- In-app messages from the team, update notices, crash and alarm problem reports.

**Not built yet**
- iPhone version (there is a waiting-list form on the website; 0 sign-ups so far).
- Push notifications (planned, via Firebase).
- Any social feature: no friends, leaderboards, groups, sharing, referrals or streak sharing.
- Play Store listing. The app is installed from a file downloaded from the website, which
  means Android shows "this file may be harmful" warnings and needs "install unknown apps"
  switched on.
- Picture ("spotter") questions: the system supports them but none are loaded.

---

## 5. Content

| Unit | Published questions |
|---|---|
| Pharmacology | 2,816 (across about 172 of 176 topics) |
| Pathology | 11 |
| Physiology | 1 |
| Anatomic Pathology | 1 |
| Internal medicine | 0 |
| Microbiology | 0 |

About 520 of the pharmacology questions are long-answer (practice only). Questions come
from past University of Nairobi papers and classmates' revision sets, with answers and
explanations rewritten and checked. Adding questions does not need an app update.

**What a free user actually gets:** only 5 pharmacology topics, about 47 questions, are open
to guests and free accounts. Everything else needs Pro.

---

## 6. Plans and prices

| Plan | Price | What it gives |
|---|---|---|
| No account | Free | Up to 3 alarms, two starter topics of 10 questions, overall accuracy |
| Free account | Free | Unlimited alarms, two more topics, progress backed up |
| Pro | KES 100 a month, KES 1,000 a year | Every topic, AI tutor and AI questions (100 a day), full stats, lock alarm volume |
| Ultra | KES 150 a month, KES 1,500 a year | Everything in Pro, 500 AI uses a day, faster support |

KES 100 is roughly 0.75 US dollars. Payment is through Paystack (M-Pesa or card) inside the
app. There is one promo code in the system; it has not been used in a real sale. There is no
free trial.

---

## 7. The numbers (launch 23 November 2026 to 1 December 2026)

All figures exclude the two founders' own accounts and phones. The sample is small; treat
percentages as rough.

### Installs and accounts

| Measure | Count |
|---|---|
| Phones that opened the app | 30 |
| Of those, signed in to an account | 27 |
| Accounts created | 28 |
| New phones per day | 23 Nov: 4, 24 Nov: 13, 25 Nov: 9, 26 Nov: 3, 27 Nov: 1, then none |

Important context: the website that hosts the download was **switched off from 27 November
to 1 December** because its free hosting allowance ran out. Nobody could download or update
the app in that window. Growth stopping on the 27th is at least partly caused by this. It is
fixed now.

All promotion so far has been word of mouth and WhatsApp class groups. There has been no
paid advertising.

### The funnel

| Step | Phones | Share of 30 |
|---|---|---|
| Opened the app | 30 | 100% |
| Used it for more than 3 minutes in total | 13 | 43% |
| Came back after more than a day | 8 | 27% |
| Answered at least one question | 7 | 23% |
| Set at least one alarm | 5 | 17% |
| Completed at least one alarm quiz | 3 | 10% |
| Answered 20 or more questions | 3 | 10% |
| Still active in the last 3 days | 5 | 17% |
| First and last use more than 7 days apart | 0 | 0% (the app is only 8 days old) |

So: 17 of 30 phones (57%) opened the app, stayed under three minutes and never came back.
Only 1 in 6 ever set an alarm, which is the entire point of the product.

### Activity

| Measure | Figure |
|---|---|
| Questions answered in total | about 230 attempts by about 8 people |
| In alarms | 103 attempts by 6 people, 42% correct |
| In question bank practice | 82 attempts by 4 people, 62% correct |
| In the first-run test quiz | 35 attempts by 8 people, 49% correct |
| In "revise missed questions" | 9 attempts by 3 people, 67% correct |
| Alarm quizzes finished (alarm stopped by answering) | 7, by 4 people |
| Alarms snoozed | 2 |
| Alarms that rang with no recorded finish | 4 (crashes or force-stops on early builds) |
| AI tutor and AI question use | 28 uses by 2 people |

Alarm accuracy of 42% is low: people are being woken by questions they mostly get wrong.
Whether that feels motivating or punishing is unknown and worth your attention.

### Money

| Measure | Figure |
|---|---|
| Real payments completed by a non-founder | 1 (KES 100, Pro, one month, M-Pesa) |
| Payment attempts started and not finished | 8 (about half were the founders testing) |
| Accounts currently on Pro or Ultra | 5, but most were granted free by the team |
| Total real revenue to date | KES 100 |

Unfinished payment attempts outnumber finished ones roughly 4 to 1. Whether that is a
payment-flow problem (M-Pesa prompt not arriving, confusing steps) or just curiosity taps
is not known.

### Versions and devices

- Versions in use: 1.0.0 on 3 phones, 1.0.2 on 14, 1.0.7 on 13. Updates are manual
  (download and reinstall), so many users sit on old builds with known alarm bugs.
- Phone makers: Xiaomi 8, Samsung 7, Tecno 7, Oppo 2, Infinix 2, others 4. Xiaomi, Tecno,
  Infinix and Oppo are known for killing background apps aggressively, which is the main
  technical threat to an alarm app.

---

## 8. What is already known or suspected

These are the team's own observations. Test them; do not just accept them.

- **Setup is a chore.** An alarm app needs several Android permissions (notifications, exact
  alarms, show over other apps, battery exemption). Early builds showed alarming red
  banners and repeated prompts. This has been softened in 1.0.7 but is still friction before
  any reward.
- **Install is scary.** No Play Store. A 65 MB file, a browser warning, and a settings switch.
- **The free offer is thin.** 47 questions in 5 topics. A student may not find the topic they
  are studying this week, conclude the app has nothing for them, and leave.
- **Early builds were unreliable.** Alarms could be dismissed by swiping the app away, and
  one phone model crashed while ringing. Fixed in 1.0.5 to 1.0.7, but first impressions were
  formed on 1.0.0 to 1.0.2.
- **Nothing brings people back.** No push notifications, no reminders, no social pull. If the
  user does not set an alarm in the first session, the app has no way to reach them again
  except email.
- **Only one year group is served.** Only Pharmacology has content.
- **No measurement of the first session.** There is no tracking of which screen people leave
  from, so the cause of the under-three-minute exits is a guess.

Ideas the team has already been given and not yet acted on:
a 7-day Pro trial for new accounts; opening a larger taste of Pharmacology for free; taking
new users straight from sign-up to setting their first alarm; emailing people on old versions;
adding anonymous funnel tracking; checking the Paystack flow end to end.

---

## 9. Constraints you must design within

- **Team:** two students, part time. One writes the product with AI assistance; builds are
  made and released by the other. Anything needing weeks of engineering must be justified.
- **Budget:** close to zero. No payment card for services. Hosting is on free tiers and a
  student cloud credit. Paid advertising is not currently possible.
- **Distribution:** direct download only for now. A Play Store account costs a one-off USD 25
  and needs a card; treat it as a possible recommendation, not a given.
- **Platform:** Android only. The iPhone version is a separate, large project.
- **Content:** must be original or used with permission. No scraping of commercial books or
  paid question banks.
- **Legal:** not yet a registered company (two individuals trading as Brainwake & Co.).
  Kenyan data protection law applies; the app collects little personal data.
- **Tools available:** an admin website (questions, users, plans, promo codes, in-app
  messages, alarm reports), a branded email sender, in-app pop-up messages, and the ability
  to add questions and change prices or free limits without releasing a new app.

---

## 10. Questions to dig into

You do not have to answer all of these, but the best analysis will address most.

**Positioning**
- Is this an alarm app that teaches, or a revision app with an alarm? Which is easier to
  explain in one sentence in a WhatsApp group, and which is easier to charge for?
- Who is the real competitor: Alarmy and other "mission" alarms, Anki, AMBOSS, UWorld and
  Osmosis, PDF past papers shared on WhatsApp, or simply the phone's own clock app?
- What is the one sentence a student would say to a friend about this?

**Activation**
- What should happen in the first 60 seconds so that a new user sets an alarm for tomorrow
  morning before they leave?
- Should permissions be asked before or after the first "aha" moment?
- Would a daytime "try a 30-second alarm now" demo raise alarm setting?

**Retention**
- What is the habit loop? The alarm itself is a daily trigger, which is rare and valuable.
  How do we make sure every user has one set?
- What makes someone keep the alarm on after the first painful morning? Streaks, visible
  progress on a topic, exam countdowns, classmates?
- Is 42% accuracy at wake-up too hard? Should difficulty adapt?

**Virality and "purple cow"**
- What about this product is worth showing someone? For example: a class leaderboard of
  who woke up and answered first, shared wake-up streaks, challenge-a-friend alarms, a
  group alarm for a study group, a public "I answered 5 pharmacology questions before 6 am"
  card, or wagers.
- Class representatives and student leaders control the WhatsApp groups. What would make
  them push it?

**Money**
- Is KES 100 a month the right price and the right unit? Compare a per-semester or
  exam-season pass, a per-unit unlock, a class bundle bought by a class rep, or a
  pay-what-you-finish model.
- Where should the free/paid line sit so that free users get hooked but still have a reason
  to pay?
- Are there payers other than the student: parents, student associations, the university,
  tutors, sponsors such as pharmaceutical or medical-book companies?
- How should the M-Pesa flow be tested and simplified?

**Expansion**
- Which should come first: more units for the same class, the same unit for other medical
  schools, other health courses, or secondary-school exam candidates (a far larger market)?
- What would a content pipeline look like that lets class members contribute questions and
  be rewarded?

---

## 11. Metrics to judge ideas against

When you estimate the effect of an idea, use these, with today's baseline:

| Metric | Today |
|---|---|
| New phones per week | about 30 in launch week, near zero since |
| Share who set an alarm on day one | about 17% (ever, not just day one) |
| Share who answer at least one question | 23% |
| Share still active after 7 days | not yet measurable; 17% active in the last 3 days |
| Free to paid conversion | 1 of 28 accounts (about 4%) |
| Payment attempts that complete | roughly 1 in 5 |
| Monthly revenue | KES 100 |

A reasonable first target to plan towards: 300 active students at one medical school, 60%
with a live alarm, 15% paying. Say whether you think that is realistic and what would have to
be true.

---

## 12. If you need more

You cannot query the live system yourself. If a specific number would change your advice,
list it at the end of your report as a request (for example "accuracy by topic for users who
quit after one alarm" or "time from sign-up to first alarm set"), and the team will pull it or
add tracking for it.
