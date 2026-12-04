# Brief: extracting Pathology questions (text and picture) for Brain O' Clock

This document stands alone: give the whole of it to the assistant, then attach the PDFs. The files it produces come back
to the main session, which checks them and loads them into the app's question bank.

---

You are helping build the question bank of **Brain O' Clock**, a revision app for medical students
(University of Nairobi, MBChB III, Pathology: Haematology and Blood Transfusion, Clinical Chemistry,
Anatomic Pathology and Immunology). The app wakes students with an alarm that only
stops when they answer questions, and also lets them practise. I will attach PDFs of questions. Turn
every usable question in them into an entry in the format below.

## Before you start: which PDFs are allowed

Only work from material the student is entitled to use: **past exam papers and CATs, and question
sets written or compiled by lecturers or classmates**. Do NOT extract from published commercial books
or question banks (PreTest, Robbins Review of Pathology, Pathoma, Rapid Review, USMLE prep books, BRS, WebPath
and the like): copying those into a paid app is copyright infringement. If a PDF is one of those, say
so and stop. (Writing brand-new questions of your own on the same facts is fine, if asked.)

## How to work through a PDF

- Go through EVERY page in order. Do not sample and do not stop early. For a long PDF, work in batches
  of about 30 to 40 pages and write one JSON file per batch, so nothing is lost and no batch is rushed.
  Say clearly which pages each file covers.
- Scanned or photographed pages: read the page image itself. Do not trust a rough text layer for names,
  numbers, units or options.
- Cover pages, contents lists, blank answer boxes and instructions carry no question: skip them.
- A question may start on one page and finish on the next: join the two.
- **Never copy a marked answer as the truth.** A ticked option, a highlighted line or a handwritten
  answer is only what one student chose, and answer keys in these compilations are often wrong. Work
  out the correct answer yourself from sound pathology (Robbins and Cotran, Hoffbrand's Essential
  Haematology, Tietz or Marshall's Clinical Chemistry, Abbas or Janeway for immunology, and WHO and
  Kenyan guidelines where practice matters, such as transfusion and HIV). Where the paper's answer
  disagrees with yours, go with what is correct and say so in `note`.
- Reference ranges and units: use SI units as used in Kenyan laboratories, and put the reference range
  in the question when the student needs it to answer.
- Some questions are carelessly written (two right options, no right option, a give-away hint left in
  an option such as "Howell-Jolly bodies (seen after splenectomy)"). Fix small flaws and say what you changed
  in `note`. If a question cannot be made fair, leave it out and list it in your report.
- If a question depends on a picture, do NOT leave it out: follow the section "Picture questions"
  below. A table or simple graph that can be put fully into words may be written into the question.

## What to produce
Write ONE JSON file per batch containing a JSON array. (Batches with picture questions are handed back
as a zip: see "Picture questions".) One object per question:

```json
{
  "source": "Haem CAT 2024 p.007 Q5",
  "type": "mcq",
  "text": "Which red cell index is characteristically reduced in iron deficiency anaemia?",
  "options": ["Mean cell volume", "Red cell distribution width", "Reticulocyte count", "Platelet count", "Total iron-binding capacity"],
  "answer": "Mean cell volume",
  "alt_answers": [],
  "marks": 1,
  "key_points": [],
  "explanation": "Iron deficiency limits haemoglobin synthesis, so red cells are small and pale: the mean cell volume and mean cell haemoglobin fall. The red cell distribution width and total iron-binding capacity rise instead, and platelets are often raised.",
  "topic_id": "path-microcytic-anaemia",
  "confidence": "high",
  "note": ""
}
```

### The three types
1. `"mcq"`: multiple choice. EXACTLY 5 distinct options, and `answer` must be copied character for
   character from one of them. If the paper gives only 4 options, add one plausible wrong fifth option
   and say "added a fifth option" in `note`. If it gives more than 5, drop the weakest wrong ones.
   "All of the above / None of the above" options may stay if they are in the paper. Strip the a./b./A)
   labels from the options. `alt_answers: []`, `key_points: []`, `marks: 1`.
   - "Which is NOT / EXCEPT" questions are fine: keep the wording.
   - A block of True/False statements: make each statement its own question of type `"saq"` with text
     "True or false: <statement>", `answer` "True" or "False", `alt_answers` ["T"] or ["F"], marks 1.
     Only include statements you are certain about.
2. `"saq"`: a typed answer that is ONE thing: a diagnosis, a cell, a test, an enzyme, a marker, an organism, a
   number, one mechanism phrase of a few words. `answer` is that thing (1 to 4 words where possible);
   `alt_answers` lists every other wording a fair marker would accept (other names and eponyms,
   abbreviations, British/American spellings, singular/plural), up to 8. `options: []`,
   `key_points: []`, `marks: 1`. These questions are asked while an alarm rings, so the answer must be
   short and unambiguous. If more than one different fact would be a correct answer, it is not an
   `saq`: make it `long` (or reword the question so only one answer fits and note that you reworded).
3. `"long"`: anything that needs several items or an explanation ("List 4...", "Give 3...",
   "Classify...", "Explain the mechanism...", "Outline...", "Describe..."). Never asked in an alarm.
   - `marks`: the marks the paper gives that part; if none is stated, the number of items asked for;
     otherwise a sensible 2 to 5.
   - `answer`: the model answer as the student would write it, compact: items separated by "; " or
     short numbered lines. No waffle. It may list more acceptable items than are needed
     ("any 4 of: ...").
   - `key_points`: what earns the marks. A list of points; each point is a list of short wordings
     (1 to 4 words each, lower case) that would show the student has that point, e.g.
     `[["microcytic","low mcv","small red cells"],["hypochromic","low mch","pale red cells"],["low ferritin","reduced ferritin"],["raised tibc","high tibc","increased transferrin"]]`.
     Give at least as many points as `marks` (more when any-N-of-many is acceptable). Each wording
     must be something a student would actually type; include common synonyms and abbreviations.
   - `options: []`, `alt_answers: []`.

### Splitting
- A question with parts a), b), c)... or i), ii), iii) becomes SEPARATE questions, one per part. Each
  must stand alone: fold any shared stem or scenario into each part's `text` ("A 45-year-old man with
  pallor and koilonychia... Which test best confirms the cause?"). Do not write "a)" in the text.
- Put the marks in `marks`, not in the text: remove "(3 marks)" from `text`.
- A 20-mark essay with no parts: break it into 2 to 4 sensible `long` questions if it naturally has
  parts (causes, pathogenesis, morphology, laboratory findings, complications...); otherwise one `long` question, marks 5.

### Text
- Fix OCR errors, spelling and obvious typos; expand unclear abbreviations where it helps (Ix →
  investigations, Dx → diagnosis, DDx → differential diagnosis); keep standard ones (MCV, ESR, HIV).
  Keep the examiner's meaning. Use British spellings as the papers do (anaemia, haemolysis, oedema).
- A question that depends on a picture is a picture question: see "Picture questions" below.
- If a question is unreadable even from the picture, skip it and mention the page in your report.

### `explanation` (every question)
Two to four sentences, about 40 to 80 words: why the answer is right, and for an mcq why the most
tempting wrong option is wrong. Teach, do not restate the question. No "The correct answer is...".

### `topic_id`
Pick the single best topic from the TOPIC LIST at the end of this document (format `topic_id | topic name`,
grouped under `## Sub unit` and `### Section`). Use the most specific lecture topic that covers the question. If truly nothing fits, use the closest and say so in `note`.

### `confidence`
- `"high"`: you are sure the answer is correct and the question is clear and fair.
- `"low"`: any doubt at all: the science is contested or guideline-dependent, the question is
  ambiguous, the scan was hard to read, you reconstructed missing words, or two options could be
  defended. Say why in `note`. Low-confidence questions are held back for a human to check, so be
  honest: a wrong answer in a medical revision app is worse than a missing question.

### `source`
"<short name of the PDF> p.<page> Q<number>" so a human can find the question again.

### Duplicates
The same question often appears more than once. Within your range, keep one copy (the clearest).

### Also leave out
- Anything unreadable even from the page image (list the page in your report).
- Long-case essays with nothing a marker could check.

## Picture questions (spotters)

A picture question is one the student cannot answer without seeing an image: a blood film, a
histology slide, a gross specimen, an X-ray, an ECG, an electrophoresis strip, a graph.

### What to hand back

One zip per batch containing:

```
batch_name.json        the questions, in the usual format plus an "image" field
pictures/              the image files the JSON refers to
```

Each picture question has one extra field naming its file, relative to the zip:

```json
{
  "source": "Haem spotters 2025 p.004 Q3",
  "type": "saq",
  "text": "Name the abnormal red cells shown in this blood film.",
  "image": "pictures/haem_2025_p004_q3.jpg",
  "options": [],
  "answer": "Sickle cells",
  "alt_answers": ["Drepanocytes", "Sickled red cells"],
  "marks": 1,
  "key_points": [],
  "explanation": "Sickle cells are elongated, crescent-shaped red cells formed when deoxygenated haemoglobin S polymerises. They are seen in sickle cell anaemia, often with target cells and Howell-Jolly bodies from hyposplenism.",
  "topic_id": "path-haemolytic-anaemia-i-congenital",
  "confidence": "high",
  "note": ""
}
```

Questions with no picture simply leave `image` out (or set it to `""`).

### Getting the picture out of the PDF

- Crop the image itself from the page: only the picture, **without** the question text, the options,
  the page number or any handwriting. If a tick, circle or written answer sits on the picture and
  cannot be cropped away, leave the question out and list it in your report.
- Keep arrows, letters and labels that the question refers to ("the structure marked A"). If the
  question needs a pointer and the picture has none, either reword the question so it does not need
  one, or leave it out.
- One file per picture. Several questions may share one picture: give them the same `image` value.
- Format: JPG for photographs and slides, PNG for line drawings, graphs and ECGs. Longest side between
  800 and 1600 pixels. Do not enlarge a small image; if it is too blurred to read the feature being
  asked about, leave the question out.
- File names: lowercase letters, digits and underscores only, unique within the zip, and traceable to
  the source, for example `haem_2025_p004_q3.jpg`.
- Do not redraw, recolour or "improve" a picture, and never generate a picture with AI: a made-up
  slide can teach a wrong appearance.

### Which pictures are allowed

The same rule as for text, and stricter in practice: pictures from **lecturers' slides, departmental
teaching sets, past papers and classmates' own photographs** are fine. Pictures taken from published
atlases, textbooks or commercial websites (Robbins, Wheater's, Pathoma, WebPath, Medscape, stock image
sites and the like) are not, even if a classmate pasted them into a revision file. If you can see a
publisher's mark, a watermark or a figure number from a book, leave the question out and say so. A
picture showing a patient's face or name must be left out.

### Writing the question

- The question must make sense with the picture and be impossible without it. If it can be answered
  from the text alone ("The red cells here are stacked like piles of coins. This is typical of..."),
  it is still acceptable, but say in `note` that the picture is illustrative only.
- Say what kind of picture it is and, where it matters, the stain and magnification: "This is a
  peripheral blood film (Leishman stain)", "H&E section of liver".
- Do not describe the diagnostic feature in the question if naming it is the point. "Name the
  inclusion arrowed in this blast cell", not "Name the red rod-shaped Auer rods".
- Prefer one-word or one-line answers (`saq`) or five-option `mcq`, so the question can be used in an
  alarm. For `saq`, list every reasonable way of writing the answer in `alt_answers`.
- "Describe this slide" or "list four features shown" is a `long` question with `key_points`, as
  described above. It will appear in practice only.
- A classic spotter often asks three things about one picture (identify, give the cause, name one
  complication). Split it into separate questions that share the picture, each able to stand alone.
- Set `confidence` to `low` whenever you are not sure you have read the picture correctly, and say
  what you saw in `note`. A human will look at every low-confidence picture question before it goes
  live.

### Extra checks for picture questions

As well as the self-check further down:

- every `image` value names a file that exists in `pictures/`, and every file in `pictures/` is used;
- no picture contains question text, options, a marked answer, a watermark or a patient's identity;
- no file is larger than about 500 KB (re-save at lower quality if it is);
- in your report, give the number of picture questions, the number left out and why.

## Checking your own work before you hand it over

Each file must be a JSON array that passes this check. Run it if you can run code; otherwise go through
the rules by hand.

```python
import json, sys
TOPICS = set()  # fill from the PATHOLOGY TOPIC LIST below: every text before " | "
data = json.load(open(sys.argv[1]))
for i, q in enumerate(data):
    where = f"entry {i} ({q.get('source', '?')})"
    assert q["type"] in ("mcq", "saq", "long"), where
    assert q["text"].strip() and q["answer"].strip(), where
    assert q["topic_id"] in TOPICS, where + " unknown topic " + q["topic_id"]
    assert len(q["explanation"].split()) >= 25, where + " explanation too short"
    assert q["confidence"] in ("high", "low"), where
    if q["type"] == "mcq":
        o = q["options"]
        assert len(o) == 5 and len({x.strip().lower() for x in o}) == 5, where + " needs 5 different options"
        assert q["answer"] in o, where + " answer is not one of the options, letter for letter"
    if q["type"] == "saq":
        assert len(q["answer"]) <= 60 and not q["options"], where
    if q["type"] == "long":
        assert q["key_points"] and q["marks"] >= 1, where
    if q["confidence"] == "low":
        assert q.get("note"), where + " low confidence needs a note saying why"
print(len(data), "questions pass")
```

## What to hand back

1. **The JSON files**, named after the PDF and its pages, for example `haem_cat_2024_p001_040.json`.
   Plain JSON only: no comments, no trailing commas, straight double quotes.
2. **A short report per file**: pages covered; how many questions of each type; how many are low
   confidence; which questions you left out and why (duplicate, unfair, unreadable); and any question
   that fitted no topic well.
3. **Topics that seem to be missing.** If several questions belong to a lecture topic that is not in
   the list, do not invent an id: put them under the closest topic, say so in `note`, and name the
   missing topic in your report.

Repeats of questions already in the app are fine to include: the main session removes them on import
(the Pathology bank is almost empty so far).

---

# PATHOLOGY TOPIC LIST

Copy the `topic_id` exactly. Format: `topic_id | topic name`.


## Haematology and Blood Transfusion

### Anaemias and red cells
path-introduction-to-haematology | Introduction to haematology
path-evaluation-of-anaemia | Evaluation of anaemia
path-microcytic-anaemia | Microcytic anaemia
path-macrocytic-anaemia | Macrocytic anaemia
path-haemolytic-anaemia-i-congenital | Haemolytic anaemia I: Congenital
path-haemolytic-anaemia-ii-acquired | Haemolytic anaemia II: Acquired
path-bone-marrow-failure | Bone marrow failure
path-hypersplenism-and-splenomegaly | Hypersplenism and splenomegaly
path-haematologic-changes-in-hiv | Haematologic changes in HIV

### Leukaemias, lymphomas and plasma cells
path-acute-leukaemia | Acute leukaemia
path-chronic-leukaemias | Chronic leukaemias
path-myeloproliferative-neoplasms | Myeloproliferative neoplasms
path-malignant-lymphomas-i | Malignant lymphomas I
path-malignant-lymphomas-ii | Malignant lymphomas II
pathology-plasma-cell-disorders | Plasma cell disorders

### Haemostasis
path-haemostasis-i-overview | Haemostasis I: Overview
path-haemostasis-ii-congenital | Haemostasis II: Congenital
path-haemostasis-iii-acquired | Haemostasis III: Acquired

### Blood transfusion
path-blood-transfusion-i | Blood Transfusion I
path-blood-transfusion-ii | Blood Transfusion II
path-blood-transfusion-iii | Blood Transfusion III
path-blood-transfusion-iv | Blood Transfusion IV

### Blood film spotters
path-haematology-spotters | Haematology spotters

## Clinical Chemistry

### Laboratory principles
path-specimen-collection-and-handling-in-clinical-chemistry | Specimen collection and handling in Clinical Chemistry
path-quality-assurance-in-clinical-chemistry | Quality Assurance in Clinical Chemistry
path-qualitative-and-quantitative-analysis | Qualitative and quantitative analysis

### Proteins, enzymes and markers
path-enzymes-isoforms-and-isoenzymes | Enzymes: Isoforms and Isoenzymes
path-plasma-proteins | Plasma proteins
path-protein-separation-techniques | Protein separation techniques
path-paraproteinaemias | Paraproteinaemias
path-cardiac-markers | Cardiac markers
path-principles-of-diagnostic-enzymology | Principles of Diagnostic Enzymology
path-tumour-markers | Tumour markers
path-fluid-and-csf-biochemistry | Fluid and CSF Biochemistry

### Liver, gut and nutrition
path-liver-function-tests | Liver Function Tests
path-nutritional-support-total-parenteral-nutrition | Nutritional support / Total Parenteral Nutrition
path-biochemistry-of-pancreatic-disease | Biochemistry of pancreatic disease
path-physiology-and-biochemical-tests-in-malabsorption | Physiology and biochemical tests in Malabsorption

### Kidney and urine
path-renal-function-tests-acute-kidney-injury | Renal Function Tests, Acute Kidney Injury
path-chronic-kidney-disease-metabolic-bone-disease-rod | Chronic Kidney Disease, Metabolic bone disease / ROD
path-nephrolithiasis | Nephrolithiasis
path-biochemical-monitoring-in-renal-replacement-therapy | Biochemical monitoring in Renal replacement therapy
path-urine-biochemistry-urinalysis | Urine Biochemistry / Urinalysis
path-acid-base-fluids-and-electrolytes | Acid-base, fluids and electrolytes

### Endocrine and metabolic
path-endocrinology-adrenal-glands | Endocrinology: Adrenal glands
path-endocrinology-thyroid-gland | Endocrinology: Thyroid gland
path-endocrinology-h-p-gonadal-axis | Endocrinology: H-P-Gonadal Axis
path-multiple-endocrine-neoplasia | Multiple endocrine neoplasia
path-paraneoplastic-endocrine-syndromes | Paraneoplastic endocrine syndromes
path-diabetes-mellitus-overview | Diabetes mellitus: Overview
path-lipids-lipoproteins-metabolic-syndrome | Lipids, Lipoproteins, Metabolic Syndrome
path-bone-biochemistry | Bone Biochemistry

## Anatomic Pathology

### General Pathology
path-general-cell-injury-and-cell-death | Cell injury, adaptation and cell death
path-general-inflammation | Inflammation (acute, chronic, granulomatous)
path-general-tissue-repair | Tissue repair and healing
path-general-haemodynamic-disorders | Haemodynamic disorders (oedema, thrombosis, embolism, infarction, shock)
path-general-neoplasia | Neoplasia: general principles
path-general-genetic-and-developmental-disorders | Genetic and developmental disorders
path-general-environmental-and-nutritional-pathology | Environmental and nutritional pathology
path-general-forensic-pathology | Forensic pathology and autopsy

### Cardiovascular system
path-introduction-to-systemic-pathology | Introduction to systemic pathology
path-rheumatic-infective-heart-diseases | Rheumatic / Infective Heart diseases
path-hypertensive-heart-disease-and-ischaemic-heart-disease | Hypertensive Heart Disease and Ischaemic Heart Disease
path-diseases-of-blood-vessels | Diseases of blood vessels
path-congenital-heart-disease | Congenital heart disease
path-cardiomyopathies | Cardiomyopathies

### Gastrointestinal tract, liver and pancreas
path-diseases-of-the-oesophagus | Diseases of the Oesophagus
path-diseases-of-the-stomach-inflammation-and-neoplastic | Diseases of the Stomach (Inflammation and Neoplastic)
path-gastrointestinal-birth-defects | Gastrointestinal Birth Defects
path-inflammatory-diseases-of-git-i-typhoid-amoebiasis | Inflammatory Diseases of GIT I (Typhoid, Amoebiasis)
path-inflammatory-diseases-of-git-ii-crohn-s-disease-and-ulcerative-col | Inflammatory Diseases of GIT II (Crohn's Disease and Ulcerative Colitis)
path-inflammatory-diseases-of-git-iii-tb-schistosomiasis-and-ischaemic- | Inflammatory Diseases of GIT III (TB, Schistosomiasis and Ischaemic Bowel Diseases)
path-pathology-of-malabsorption | Pathology of Malabsorption
path-tumours-of-large-and-small-bowel | Tumours of large and small bowel
path-diseases-of-pancreas-and-gall-bladder | Diseases of Pancreas and Gall Bladder
path-liver-pathology-i-viral-bacterial-parasitic-fungal | Liver Pathology I (Viral, Bacterial, Parasitic, Fungal)
path-liver-pathology-ii-alcoholic-liver-disease-fibrosis-cirrhosis-neop | Liver Pathology II (Alcoholic Liver Disease, Fibrosis, Cirrhosis, Neoplasia)

### Respiratory system
path-pulmonary-tb-pneumonias | Pulmonary TB / Pneumonias
path-chronic-obstructive-pulmonary-diseases | Chronic Obstructive Pulmonary Diseases
path-tumours-of-upper-airway | Tumours of upper airway
path-tumours-of-the-lung-and-pleura | Tumours of the lung and pleura

### Breast and genital tract
path-pathology-of-the-breast | Pathology of the Breast
path-diseases-of-the-female-genital-tract-vulvovagina-and-cervix | Diseases of the Female Genital Tract (Vulvovagina and Cervix)
path-female-genital-tract-endometrium | Female Genital Tract (Endometrium)
path-female-genital-tract-myometrium-fallopian-tubes | Female Genital Tract (Myometrium, Fallopian Tubes)
path-diseases-of-the-ovary | Diseases of the ovary
path-diseases-of-male-genital-tract-testis-prostate-and-others | Diseases of Male Genital Tract (Testis, Prostate and Others)

### Kidney and urinary tract
path-congenital-urinary-tract-abnormalities | Congenital Urinary Tract Abnormalities
path-pyelonephritis-urinary-tract-infections-and-kidney-tumours | Pyelonephritis, Urinary Tract Infections and Kidney tumours
path-glomerulonephritides-i | Glomerulonephritides I
path-glomerulonephritides-ii | Glomerulonephritides II

### Nervous system
path-congenital-anomalies-of-cns | Congenital anomalies of CNS
path-cerebrovascular-diseases-non-traumatic | Cerebrovascular Diseases (Non-traumatic)
path-cns-infections | CNS Infections
path-pathology-of-head-injury | Pathology of Head Injury
path-tumours-of-the-cns-and-peripheral-nervous-system | Tumours of the CNS and Peripheral Nervous System
path-neurodegenerative-diseases | Neurodegenerative diseases

### Skin, bone and joints
path-inflammatory-lesions-precancerous-lesions-and-tumours-of-the-skin | Inflammatory Lesions, Precancerous Lesions and Tumours of the Skin
path-pathology-of-bone-and-cartilage-i-infections-non-infectious-diseas | Pathology of Bone and Cartilage I (Infections, non-infectious diseases and Diseases of the joints)
path-pathology-of-bone-and-cartilage-ii-tumours | Pathology of Bone and Cartilage II (Tumours)

### Lymph nodes, endocrine and HIV
path-benign-lesions-of-lymph-nodes | Benign lesions of lymph nodes
path-neoplastic-lesions-of-lymph-nodes | Neoplastic lesions of lymph nodes
path-tumours-of-the-endocrine-glands-paraneoplastic-syndromes | Tumours of the endocrine glands / Paraneoplastic syndromes
path-pathology-of-hiv-aids | Pathology of HIV/AIDS

### Histopathology spotters
path-histology-spotters | Histopathology spotters

## Immunology

### Foundations
path-overview-of-the-immune-response | Overview of the Immune Response
path-introduction-to-clinical-immunology | Introduction to Clinical Immunology
path-antibody-antigen-reactions | Antibody-Antigen Reactions
path-monoclonal-antibodies-generation-and-applications | Monoclonal Antibodies: Generation and Applications
path-immune-regulation-immunosuppression-and-immunopotentiation | Immune regulation: Immunosuppression and Immunopotentiation
path-cytokines-and-cytokine-therapy | Cytokines and Cytokine Therapy
path-immunotolerance | Immunotolerance
path-inflammation-and-laboratory-measures-of-acute-inflammation | Inflammation and Laboratory Measures of Acute Inflammation

### Laboratory techniques
path-introduction-to-immunoassays | Introduction to Immunoassays
path-elisa-and-chemiluminescent-immunoassays | ELISA and Chemiluminescent Immunoassays
path-immunoprecipitation-agglutination-assays-and-immunoblots | Immunoprecipitation, Agglutination Assays and Immunoblots
path-complement-assays | Complement Assays
path-flow-cytometry | Flow Cytometry
path-lymphocyte-proliferation-assays | Lymphocyte Proliferation Assays
path-dna-analysis-techniques | DNA Analysis Techniques
path-polymerase-chain-reaction-pcr | Polymerase Chain Reaction (PCR)
path-major-histocompatibility-mhc-assays | Major Histocompatibility (MHC) Assays
path-specimen-collection-handling-and-processing-in-the-immunology-labo | Specimen collection, handling and processing in the Immunology Laboratory
path-quality-control-in-the-immunology-laboratory | Quality Control in the Immunology Laboratory

### Infection and immunity
path-bacterial-evasion-of-immune-defence | Bacterial Evasion of Immune Defence
path-viral-evasion-of-immune-defence | Viral Evasion of Immune Defence
path-fungal-evasion-of-immune-defence | Fungal Evasion of Immune Defence
path-parasite-evasion-of-immune-defence | Parasite Evasion of Immune Defence
path-immunopathology-of-infectious-diseases | Immunopathology of Infectious Diseases
path-serology-immunology-and-molecular-testing-in-infectious-disease | Serology, Immunology and Molecular Testing in Infectious Disease
path-immunization-vaccination | Immunization / Vaccination

### Immunodeficiency
path-overview-of-immunodeficiency-disorders | Overview of Immunodeficiency Disorders
path-primary-and-secondary-antibody-deficiencies | Primary (and Secondary) Antibody Deficiencies
path-t-cell-deficiencies-including-severe-combined-immunodeficiency | T Cell Deficiencies including Severe Combined Immunodeficiency
path-phagocyte-defects | Phagocyte Defects
path-secondary-immunodeficiency-and-immunology-of-hiv | Secondary Immunodeficiency and Immunology of HIV
path-approach-to-the-immunodeficient-patient-laboratory-evaluation | Approach to the Immunodeficient Patient: Laboratory Evaluation

### Hypersensitivity and allergy
path-overview-of-hypersensitivity-reactions | Overview of Hypersensitivity Reactions
path-allergic-diseases | Allergic Diseases
path-mechanisms-of-tissue-injury-in-antibody-mediated-hypersensitivity- | Mechanisms of Tissue Injury in Antibody-Mediated Hypersensitivity Reactions
path-mechanisms-of-tissue-injury-in-cell-mediated-hypersensitivity-reac | Mechanisms of Tissue Injury in Cell-Mediated Hypersensitivity Reactions
path-immunopathogenesis-of-haemolytic-disease-of-the-newborn | Immunopathogenesis of Haemolytic Disease of the Newborn
path-immunological-basis-of-transfusion-related-reactions | Immunological Basis of Transfusion Related Reactions

### Autoimmunity and inflammatory disease
path-autoimmunity-and-autoimmune-disorders | Autoimmunity and Autoimmune Disorders
path-immunological-basis-of-systemic-lupus-erythematosus | Immunological Basis of Systemic Lupus Erythematosus
path-immunological-basis-of-rheumatoid-arthritis | Immunological Basis of Rheumatoid Arthritis
path-immunological-basis-of-inflammatory-disorders-of-the-gastrointesti | Immunological Basis of Inflammatory Disorders of the Gastrointestinal Tract
path-immunological-basis-of-vasculitides | Immunological Basis of Vasculitides
path-laboratory-testing-in-autoimmune-diseases | Laboratory Testing in Autoimmune Diseases
path-immunoglobulins-in-inflammatory-and-neoplastic-conditions | Immunoglobulins in Inflammatory and Neoplastic Conditions

### Tumour and transplant immunology
path-overview-of-tumour-immunology | Overview of Tumour Immunology
path-immunodiagnosis-and-immunotherapy-in-cancer | Immunodiagnosis and Immunotherapy in Cancer
path-overview-of-transplantation-immunology-transplant-rejection-and-gr | Overview of Transplantation Immunology, Transplant Rejection and Graft vs Host Disease
path-donor-recipient-matching-in-transplantation | Donor-Recipient Matching in Transplantation
