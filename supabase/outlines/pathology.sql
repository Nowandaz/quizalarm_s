-- The Pathology outline: one unit with four sub units (Haematology and Blood
-- Transfusion, Clinical Chemistry, Anatomic Pathology, Immunology), from the
-- University of Nairobi MBChB III 2026/2027 unit lecture topics. Topics are
-- empty until questions are added. General Pathology and Acid-base, fluids and
-- electrolytes are not in the lecture list: added because past papers ask them.
-- Safe to run again.

update public.units set name = 'Pathology', description = 'Haematology and Blood Transfusion, Clinical Chemistry, Anatomic Pathology and Immunology (MBChB III).', deleted_at = null where id = 'pathology';

insert into public.sections (id, unit_id, kind, name, sort_order) values ('pathology-sub-haematology', 'pathology', 'subunit', 'Haematology and Blood Transfusion', 0)
  on conflict (id) do update set name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-haematology-anaemias-and-red-cells', 'pathology', 'pathology-sub-haematology', 'section', 'Anaemias and red cells', 0)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-introduction-to-haematology', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Introduction to haematology', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-evaluation-of-anaemia', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Evaluation of anaemia', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-microcytic-anaemia', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Microcytic anaemia', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-macrocytic-anaemia', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Macrocytic anaemia', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haemolytic-anaemia-i-congenital', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Haemolytic anaemia I: Congenital', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haemolytic-anaemia-ii-acquired', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Haemolytic anaemia II: Acquired', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-bone-marrow-failure', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Bone marrow failure', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-hypersplenism-and-splenomegaly', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Hypersplenism and splenomegaly', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haematologic-changes-in-hiv', 'pathology', 'pathology-sec-haematology-anaemias-and-red-cells', 'Haematologic changes in HIV', 8)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'pathology', 'pathology-sub-haematology', 'section', 'Leukaemias, lymphomas and plasma cells', 1)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-acute-leukaemia', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Acute leukaemia', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-chronic-leukaemias', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Chronic leukaemias', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-myeloproliferative-neoplasms', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Myeloproliferative neoplasms', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-malignant-lymphomas-i', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Malignant lymphomas I', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-malignant-lymphomas-ii', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Malignant lymphomas II', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('pathology-plasma-cell-disorders', 'pathology', 'pathology-sec-haematology-leukaemias-lymphomas-and-plasma-cells', 'Plasma cell disorders', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-haematology-haemostasis', 'pathology', 'pathology-sub-haematology', 'section', 'Haemostasis', 2)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haemostasis-i-overview', 'pathology', 'pathology-sec-haematology-haemostasis', 'Haemostasis I: Overview', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haemostasis-ii-congenital', 'pathology', 'pathology-sec-haematology-haemostasis', 'Haemostasis II: Congenital', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-haemostasis-iii-acquired', 'pathology', 'pathology-sec-haematology-haemostasis', 'Haemostasis III: Acquired', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-haematology-blood-transfusion', 'pathology', 'pathology-sub-haematology', 'section', 'Blood transfusion', 3)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-blood-transfusion-i', 'pathology', 'pathology-sec-haematology-blood-transfusion', 'Blood Transfusion I', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-blood-transfusion-ii', 'pathology', 'pathology-sec-haematology-blood-transfusion', 'Blood Transfusion II', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-blood-transfusion-iii', 'pathology', 'pathology-sec-haematology-blood-transfusion', 'Blood Transfusion III', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-blood-transfusion-iv', 'pathology', 'pathology-sec-haematology-blood-transfusion', 'Blood Transfusion IV', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;

insert into public.sections (id, unit_id, kind, name, sort_order) values ('pathology-sub-clinical-chemistry', 'pathology', 'subunit', 'Clinical Chemistry', 1)
  on conflict (id) do update set name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-clinical-che-laboratory-principles', 'pathology', 'pathology-sub-clinical-chemistry', 'section', 'Laboratory principles', 0)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-specimen-collection-and-handling-in-clinical-chemistry', 'pathology', 'pathology-sec-clinical-che-laboratory-principles', 'Specimen collection and handling in Clinical Chemistry', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-quality-assurance-in-clinical-chemistry', 'pathology', 'pathology-sec-clinical-che-laboratory-principles', 'Quality Assurance in Clinical Chemistry', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-qualitative-and-quantitative-analysis', 'pathology', 'pathology-sec-clinical-che-laboratory-principles', 'Qualitative and quantitative analysis', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-clinical-che-proteins-enzymes-and-markers', 'pathology', 'pathology-sub-clinical-chemistry', 'section', 'Proteins, enzymes and markers', 1)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-enzymes-isoforms-and-isoenzymes', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Enzymes: Isoforms and Isoenzymes', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-plasma-proteins', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Plasma proteins', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-protein-separation-techniques', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Protein separation techniques', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-paraproteinaemias', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Paraproteinaemias', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-cardiac-markers', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Cardiac markers', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-principles-of-diagnostic-enzymology', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Principles of Diagnostic Enzymology', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumour-markers', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Tumour markers', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-fluid-and-csf-biochemistry', 'pathology', 'pathology-sec-clinical-che-proteins-enzymes-and-markers', 'Fluid and CSF Biochemistry', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-clinical-che-liver-gut-and-nutrition', 'pathology', 'pathology-sub-clinical-chemistry', 'section', 'Liver, gut and nutrition', 2)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-liver-function-tests', 'pathology', 'pathology-sec-clinical-che-liver-gut-and-nutrition', 'Liver Function Tests', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-nutritional-support-total-parenteral-nutrition', 'pathology', 'pathology-sec-clinical-che-liver-gut-and-nutrition', 'Nutritional support / Total Parenteral Nutrition', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-biochemistry-of-pancreatic-disease', 'pathology', 'pathology-sec-clinical-che-liver-gut-and-nutrition', 'Biochemistry of pancreatic disease', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-physiology-and-biochemical-tests-in-malabsorption', 'pathology', 'pathology-sec-clinical-che-liver-gut-and-nutrition', 'Physiology and biochemical tests in Malabsorption', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-clinical-che-kidney-and-urine', 'pathology', 'pathology-sub-clinical-chemistry', 'section', 'Kidney and urine', 3)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-renal-function-tests-acute-kidney-injury', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Renal Function Tests, Acute Kidney Injury', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-chronic-kidney-disease-metabolic-bone-disease-rod', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Chronic Kidney Disease, Metabolic bone disease / ROD', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-nephrolithiasis', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Nephrolithiasis', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-biochemical-monitoring-in-renal-replacement-therapy', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Biochemical monitoring in Renal replacement therapy', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-urine-biochemistry-urinalysis', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Urine Biochemistry / Urinalysis', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-acid-base-fluids-and-electrolytes', 'pathology', 'pathology-sec-clinical-che-kidney-and-urine', 'Acid-base, fluids and electrolytes', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-clinical-che-endocrine-and-metabolic', 'pathology', 'pathology-sub-clinical-chemistry', 'section', 'Endocrine and metabolic', 4)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-endocrinology-adrenal-glands', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Endocrinology: Adrenal glands', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-endocrinology-thyroid-gland', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Endocrinology: Thyroid gland', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-endocrinology-h-p-gonadal-axis', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Endocrinology: H-P-Gonadal Axis', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-multiple-endocrine-neoplasia', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Multiple endocrine neoplasia', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-paraneoplastic-endocrine-syndromes', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Paraneoplastic endocrine syndromes', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diabetes-mellitus-overview', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Diabetes mellitus: Overview', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-lipids-lipoproteins-metabolic-syndrome', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Lipids, Lipoproteins, Metabolic Syndrome', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-bone-biochemistry', 'pathology', 'pathology-sec-clinical-che-endocrine-and-metabolic', 'Bone Biochemistry', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;

insert into public.sections (id, unit_id, kind, name, sort_order) values ('pathology-sub-anatomical-pathology', 'pathology', 'subunit', 'Anatomic Pathology', 2)
  on conflict (id) do update set name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-general-pathology', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'General Pathology', 0)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-cell-injury-and-cell-death', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Cell injury, adaptation and cell death', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-inflammation', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Inflammation (acute, chronic, granulomatous)', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-tissue-repair', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Tissue repair and healing', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-haemodynamic-disorders', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Haemodynamic disorders (oedema, thrombosis, embolism, infarction, shock)', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-neoplasia', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Neoplasia: general principles', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-genetic-and-developmental-disorders', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Genetic and developmental disorders', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-environmental-and-nutritional-pathology', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Environmental and nutritional pathology', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-general-forensic-pathology', 'pathology', 'pathology-sec-anatomical-p-general-pathology', 'Forensic pathology and autopsy', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-cardiovascular-system', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Cardiovascular system', 1)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-introduction-to-systemic-pathology', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Introduction to systemic pathology', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-rheumatic-infective-heart-diseases', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Rheumatic / Infective Heart diseases', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-hypertensive-heart-disease-and-ischaemic-heart-disease', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Hypertensive Heart Disease and Ischaemic Heart Disease', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-blood-vessels', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Diseases of blood vessels', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-congenital-heart-disease', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Congenital heart disease', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-cardiomyopathies', 'pathology', 'pathology-sec-anatomical-p-cardiovascular-system', 'Cardiomyopathies', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Gastrointestinal tract, liver and pancreas', 2)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-the-oesophagus', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Diseases of the Oesophagus', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-the-stomach-inflammation-and-neoplastic', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Diseases of the Stomach (Inflammation and Neoplastic)', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-gastrointestinal-birth-defects', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Gastrointestinal Birth Defects', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-inflammatory-diseases-of-git-i-typhoid-amoebiasis', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Inflammatory Diseases of GIT I (Typhoid, Amoebiasis)', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-inflammatory-diseases-of-git-ii-crohn-s-disease-and-ulcerative-col', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Inflammatory Diseases of GIT II (Crohn''s Disease and Ulcerative Colitis)', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-inflammatory-diseases-of-git-iii-tb-schistosomiasis-and-ischaemic-', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Inflammatory Diseases of GIT III (TB, Schistosomiasis and Ischaemic Bowel Diseases)', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-malabsorption', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Pathology of Malabsorption', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumours-of-large-and-small-bowel', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Tumours of large and small bowel', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-pancreas-and-gall-bladder', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Diseases of Pancreas and Gall Bladder', 8)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-liver-pathology-i-viral-bacterial-parasitic-fungal', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Liver Pathology I (Viral, Bacterial, Parasitic, Fungal)', 9)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-liver-pathology-ii-alcoholic-liver-disease-fibrosis-cirrhosis-neop', 'pathology', 'pathology-sec-anatomical-p-gastrointestinal-tract-liver-and-panc', 'Liver Pathology II (Alcoholic Liver Disease, Fibrosis, Cirrhosis, Neoplasia)', 10)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-respiratory-system', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Respiratory system', 3)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pulmonary-tb-pneumonias', 'pathology', 'pathology-sec-anatomical-p-respiratory-system', 'Pulmonary TB / Pneumonias', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-chronic-obstructive-pulmonary-diseases', 'pathology', 'pathology-sec-anatomical-p-respiratory-system', 'Chronic Obstructive Pulmonary Diseases', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumours-of-upper-airway', 'pathology', 'pathology-sec-anatomical-p-respiratory-system', 'Tumours of upper airway', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumours-of-the-lung-and-pleura', 'pathology', 'pathology-sec-anatomical-p-respiratory-system', 'Tumours of the lung and pleura', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-breast-and-genital-tract', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Breast and genital tract', 4)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-the-breast', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Pathology of the Breast', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-the-female-genital-tract-vulvovagina-and-cervix', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Diseases of the Female Genital Tract (Vulvovagina and Cervix)', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-female-genital-tract-endometrium', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Female Genital Tract (Endometrium)', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-female-genital-tract-myometrium-fallopian-tubes', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Female Genital Tract (Myometrium, Fallopian Tubes)', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-the-ovary', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Diseases of the ovary', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-diseases-of-male-genital-tract-testis-prostate-and-others', 'pathology', 'pathology-sec-anatomical-p-breast-and-genital-tract', 'Diseases of Male Genital Tract (Testis, Prostate and Others)', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-kidney-and-urinary-tract', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Kidney and urinary tract', 5)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-congenital-urinary-tract-abnormalities', 'pathology', 'pathology-sec-anatomical-p-kidney-and-urinary-tract', 'Congenital Urinary Tract Abnormalities', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pyelonephritis-urinary-tract-infections-and-kidney-tumours', 'pathology', 'pathology-sec-anatomical-p-kidney-and-urinary-tract', 'Pyelonephritis, Urinary Tract Infections and Kidney tumours', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-glomerulonephritides-i', 'pathology', 'pathology-sec-anatomical-p-kidney-and-urinary-tract', 'Glomerulonephritides I', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-glomerulonephritides-ii', 'pathology', 'pathology-sec-anatomical-p-kidney-and-urinary-tract', 'Glomerulonephritides II', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-nervous-system', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Nervous system', 6)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-congenital-anomalies-of-cns', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'Congenital anomalies of CNS', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-cerebrovascular-diseases-non-traumatic', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'Cerebrovascular Diseases (Non-traumatic)', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-cns-infections', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'CNS Infections', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-head-injury', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'Pathology of Head Injury', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumours-of-the-cns-and-peripheral-nervous-system', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'Tumours of the CNS and Peripheral Nervous System', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-neurodegenerative-diseases', 'pathology', 'pathology-sec-anatomical-p-nervous-system', 'Neurodegenerative diseases', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-skin-bone-and-joints', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Skin, bone and joints', 7)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-inflammatory-lesions-precancerous-lesions-and-tumours-of-the-skin', 'pathology', 'pathology-sec-anatomical-p-skin-bone-and-joints', 'Inflammatory Lesions, Precancerous Lesions and Tumours of the Skin', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-bone-and-cartilage-i-infections-non-infectious-diseas', 'pathology', 'pathology-sec-anatomical-p-skin-bone-and-joints', 'Pathology of Bone and Cartilage I (Infections, non-infectious diseases and Diseases of the joints)', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-bone-and-cartilage-ii-tumours', 'pathology', 'pathology-sec-anatomical-p-skin-bone-and-joints', 'Pathology of Bone and Cartilage II (Tumours)', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-anatomical-p-lymph-nodes-endocrine-and-hiv', 'pathology', 'pathology-sub-anatomical-pathology', 'section', 'Lymph nodes, endocrine and HIV', 8)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-benign-lesions-of-lymph-nodes', 'pathology', 'pathology-sec-anatomical-p-lymph-nodes-endocrine-and-hiv', 'Benign lesions of lymph nodes', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-neoplastic-lesions-of-lymph-nodes', 'pathology', 'pathology-sec-anatomical-p-lymph-nodes-endocrine-and-hiv', 'Neoplastic lesions of lymph nodes', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-tumours-of-the-endocrine-glands-paraneoplastic-syndromes', 'pathology', 'pathology-sec-anatomical-p-lymph-nodes-endocrine-and-hiv', 'Tumours of the endocrine glands / Paraneoplastic syndromes', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-pathology-of-hiv-aids', 'pathology', 'pathology-sec-anatomical-p-lymph-nodes-endocrine-and-hiv', 'Pathology of HIV/AIDS', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;

insert into public.sections (id, unit_id, kind, name, sort_order) values ('pathology-sub-immunology', 'pathology', 'subunit', 'Immunology', 3)
  on conflict (id) do update set name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-foundations', 'pathology', 'pathology-sub-immunology', 'section', 'Foundations', 0)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-overview-of-the-immune-response', 'pathology', 'pathology-sec-immunology-foundations', 'Overview of the Immune Response', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-introduction-to-clinical-immunology', 'pathology', 'pathology-sec-immunology-foundations', 'Introduction to Clinical Immunology', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-antibody-antigen-reactions', 'pathology', 'pathology-sec-immunology-foundations', 'Antibody-Antigen Reactions', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-monoclonal-antibodies-generation-and-applications', 'pathology', 'pathology-sec-immunology-foundations', 'Monoclonal Antibodies: Generation and Applications', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immune-regulation-immunosuppression-and-immunopotentiation', 'pathology', 'pathology-sec-immunology-foundations', 'Immune regulation: Immunosuppression and Immunopotentiation', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-cytokines-and-cytokine-therapy', 'pathology', 'pathology-sec-immunology-foundations', 'Cytokines and Cytokine Therapy', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunotolerance', 'pathology', 'pathology-sec-immunology-foundations', 'Immunotolerance', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-inflammation-and-laboratory-measures-of-acute-inflammation', 'pathology', 'pathology-sec-immunology-foundations', 'Inflammation and Laboratory Measures of Acute Inflammation', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-laboratory-techniques', 'pathology', 'pathology-sub-immunology', 'section', 'Laboratory techniques', 1)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-introduction-to-immunoassays', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Introduction to Immunoassays', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-elisa-and-chemiluminescent-immunoassays', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'ELISA and Chemiluminescent Immunoassays', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunoprecipitation-agglutination-assays-and-immunoblots', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Immunoprecipitation, Agglutination Assays and Immunoblots', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-complement-assays', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Complement Assays', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-flow-cytometry', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Flow Cytometry', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-lymphocyte-proliferation-assays', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Lymphocyte Proliferation Assays', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-dna-analysis-techniques', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'DNA Analysis Techniques', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-polymerase-chain-reaction-pcr', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Polymerase Chain Reaction (PCR)', 7)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-major-histocompatibility-mhc-assays', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Major Histocompatibility (MHC) Assays', 8)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-specimen-collection-handling-and-processing-in-the-immunology-labo', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Specimen collection, handling and processing in the Immunology Laboratory', 9)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-quality-control-in-the-immunology-laboratory', 'pathology', 'pathology-sec-immunology-laboratory-techniques', 'Quality Control in the Immunology Laboratory', 10)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-infection-and-immunity', 'pathology', 'pathology-sub-immunology', 'section', 'Infection and immunity', 2)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-bacterial-evasion-of-immune-defence', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Bacterial Evasion of Immune Defence', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-viral-evasion-of-immune-defence', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Viral Evasion of Immune Defence', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-fungal-evasion-of-immune-defence', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Fungal Evasion of Immune Defence', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-parasite-evasion-of-immune-defence', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Parasite Evasion of Immune Defence', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunopathology-of-infectious-diseases', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Immunopathology of Infectious Diseases', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-serology-immunology-and-molecular-testing-in-infectious-disease', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Serology, Immunology and Molecular Testing in Infectious Disease', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunization-vaccination', 'pathology', 'pathology-sec-immunology-infection-and-immunity', 'Immunization / Vaccination', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-immunodeficiency', 'pathology', 'pathology-sub-immunology', 'section', 'Immunodeficiency', 3)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-overview-of-immunodeficiency-disorders', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'Overview of Immunodeficiency Disorders', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-primary-and-secondary-antibody-deficiencies', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'Primary (and Secondary) Antibody Deficiencies', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-t-cell-deficiencies-including-severe-combined-immunodeficiency', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'T Cell Deficiencies including Severe Combined Immunodeficiency', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-phagocyte-defects', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'Phagocyte Defects', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-secondary-immunodeficiency-and-immunology-of-hiv', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'Secondary Immunodeficiency and Immunology of HIV', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-approach-to-the-immunodeficient-patient-laboratory-evaluation', 'pathology', 'pathology-sec-immunology-immunodeficiency', 'Approach to the Immunodeficient Patient: Laboratory Evaluation', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-hypersensitivity-and-allergy', 'pathology', 'pathology-sub-immunology', 'section', 'Hypersensitivity and allergy', 4)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-overview-of-hypersensitivity-reactions', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Overview of Hypersensitivity Reactions', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-allergic-diseases', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Allergic Diseases', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-mechanisms-of-tissue-injury-in-antibody-mediated-hypersensitivity-', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Mechanisms of Tissue Injury in Antibody-Mediated Hypersensitivity Reactions', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-mechanisms-of-tissue-injury-in-cell-mediated-hypersensitivity-reac', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Mechanisms of Tissue Injury in Cell-Mediated Hypersensitivity Reactions', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunopathogenesis-of-haemolytic-disease-of-the-newborn', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Immunopathogenesis of Haemolytic Disease of the Newborn', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunological-basis-of-transfusion-related-reactions', 'pathology', 'pathology-sec-immunology-hypersensitivity-and-allergy', 'Immunological Basis of Transfusion Related Reactions', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'pathology', 'pathology-sub-immunology', 'section', 'Autoimmunity and inflammatory disease', 5)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-autoimmunity-and-autoimmune-disorders', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Autoimmunity and Autoimmune Disorders', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunological-basis-of-systemic-lupus-erythematosus', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Immunological Basis of Systemic Lupus Erythematosus', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunological-basis-of-rheumatoid-arthritis', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Immunological Basis of Rheumatoid Arthritis', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunological-basis-of-inflammatory-disorders-of-the-gastrointesti', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Immunological Basis of Inflammatory Disorders of the Gastrointestinal Tract', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunological-basis-of-vasculitides', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Immunological Basis of Vasculitides', 4)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-laboratory-testing-in-autoimmune-diseases', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Laboratory Testing in Autoimmune Diseases', 5)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunoglobulins-in-inflammatory-and-neoplastic-conditions', 'pathology', 'pathology-sec-immunology-autoimmunity-and-inflammatory-disease', 'Immunoglobulins in Inflammatory and Neoplastic Conditions', 6)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.sections (id, unit_id, parent_id, kind, name, sort_order) values ('pathology-sec-immunology-tumour-and-transplant-immunology', 'pathology', 'pathology-sub-immunology', 'section', 'Tumour and transplant immunology', 6)
  on conflict (id) do update set parent_id = excluded.parent_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-overview-of-tumour-immunology', 'pathology', 'pathology-sec-immunology-tumour-and-transplant-immunology', 'Overview of Tumour Immunology', 0)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-immunodiagnosis-and-immunotherapy-in-cancer', 'pathology', 'pathology-sec-immunology-tumour-and-transplant-immunology', 'Immunodiagnosis and Immunotherapy in Cancer', 1)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-overview-of-transplantation-immunology-transplant-rejection-and-gr', 'pathology', 'pathology-sec-immunology-tumour-and-transplant-immunology', 'Overview of Transplantation Immunology, Transplant Rejection and Graft vs Host Disease', 2)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;
insert into public.topics (id, unit_id, section_id, name, sort_order) values ('path-donor-recipient-matching-in-transplantation', 'pathology', 'pathology-sec-immunology-tumour-and-transplant-immunology', 'Donor-Recipient Matching in Transplantation', 3)
  on conflict (id) do update set section_id = excluded.section_id, name = excluded.name, sort_order = excluded.sort_order, deleted_at = null;

-- The picture (spotter) sections that were already there stay, after the lecture sections.
update public.sections set name = 'Blood film spotters', sort_order = 90 where id = 'pathology-sec-blood-film';
update public.sections set name = 'Histopathology spotters', sort_order = 90 where id = 'pathology-sec-histopathology';
update public.sections set name = 'Histopathology spotters', sort_order = 90 where id = 'pathology-sec-histopathology';

-- "Anatomic Pathology" used to be a unit of its own; it is now a sub unit here.
-- Its one question (a Crohn's disease slide) moves to the matching topic.
update public.questions set topic_id = 'path-inflammatory-diseases-of-git-ii-crohn-s-disease-and-ulcerative-col' where topic_id = 'anatomic-pathology-git';
update public.topics set deleted_at = coalesce(deleted_at, now()) where id = 'anatomic-pathology-git';
update public.sections set deleted_at = coalesce(deleted_at, now()) where unit_id = 'anatomic-pathology';
update public.units set deleted_at = coalesce(deleted_at, now()) where id = 'anatomic-pathology';
