% The facts in this file describe one fictional case in Lahore, Pakistan. Positive facts are
% recorded explicitly; a missing fact means "not known", not "false".

:- dynamic case_suspect/2,
           motive_fact/2,
           weapon_access/2,
           scene_presence/3,
           scene_absence/3,
           alibi_status/3,
           fuzzy_input/3.

% crime_case(CaseId, CrimeType, Location, DateTime, Weapon).
crime_case(case_2025_031,
           burglary,
           shah_alam_market_warehouse,
           date_time(2025, 11, 18, 21, 30),
           crowbar).

case_victim(case_2025_031, sana_iqbal).
case_location_name(case_2025_031,
                   "Shah Alam Market warehouse, Lahore, Punjab, Pakistan").
case_time_zone(case_2025_031, 'Pakistan Standard Time (PKT, UTC+05:00)').
victim(sana_iqbal).

% Suspects are linked to the case rather than inferred from unrelated records.
case_suspect(case_2025_031, hamza_siddiqui).
case_suspect(case_2025_031, ayesha_malik).
case_suspect(case_2025_031, bilal_ahmed).
case_suspect(case_2025_031, zainab_shah).
case_suspect(case_2025_031, usman_ali).

person_name(sana_iqbal, "Sana Iqbal").
person_name(hamza_siddiqui, "Hamza Siddiqui").
person_name(ayesha_malik, "Ayesha Malik").
person_name(bilal_ahmed, "Bilal Ahmed").
person_name(zainab_shah, "Zainab Shah").
person_name(usman_ali, "Usman Ali").

% Motive records are possible investigative leads, not proof of guilt.
motive_fact(hamza_siddiqui, supplier_payment_dispute).
motive_fact(ayesha_malik, previous_employment_grievance).
motive_fact(zainab_shah, unpaid_textile_invoice).
motive_fact(usman_ali, personal_loan_arrears).
% Bilal Ahmed has no recorded motive fact.

% Weapon access is recorded by weapon. Only access to the case weapon counts
% as means under the rule in rules.pl.
weapon_access(hamza_siddiqui, crowbar).
weapon_access(ayesha_malik, crowbar).
weapon_access(bilal_ahmed, crowbar).
weapon_access(zainab_shah, bolt_cutter).
weapon_access(usman_ali, crowbar).

% Presence is recorded at a location and time. The rule compares both with the
% crime record before concluding that a person was at this crime scene.
scene_presence(hamza_siddiqui,
               shah_alam_market_warehouse,
               date_time(2025, 11, 18, 21, 30)).
scene_presence(ayesha_malik,
               shah_alam_market_warehouse,
               date_time(2025, 11, 18, 21, 30)).
scene_presence(bilal_ahmed,
               shah_alam_market_warehouse,
               date_time(2025, 11, 18, 21, 30)).
scene_presence(zainab_shah,
               shah_alam_market_warehouse,
               date_time(2025, 11, 18, 21, 30)).

% A separate fact records affirmative evidence that Usman was elsewhere.
scene_absence(usman_ali, case_2025_031, market_entry_camera_log).

% alibi_status(Person, Status, Record).
% Only "verified" establishes has_alibi/1. Other statuses do not prove an
% alibi false; they mean that one is not established by the current facts.
alibi_status(hamza_siddiqui, not_provided, no_statement_on_file).
alibi_status(ayesha_malik, verified, shop_register_and_two_witnesses).
alibi_status(bilal_ahmed, unverified, statement_awaiting_family_confirmation).
alibi_status(zainab_shah, unverified, employer_statement_pending).
alibi_status(usman_ali, not_provided, no_statement_on_file).

% Illustrative 0..10 ratings for the fuzzy demonstration, not additional
% evidence or changes to the investigation rule. "unknown" stays unknown.
fuzzy_input(hamza_siddiqui, motive_strength, 8.5).
fuzzy_input(hamza_siddiqui, access_strength, 9).
fuzzy_input(hamza_siddiqui, presence_strength, 9).
fuzzy_input(hamza_siddiqui, whereabouts_strength, 1).

fuzzy_input(ayesha_malik, motive_strength, 7).
fuzzy_input(ayesha_malik, access_strength, 8).
fuzzy_input(ayesha_malik, presence_strength, 9).
fuzzy_input(ayesha_malik, whereabouts_strength, 9).

fuzzy_input(bilal_ahmed, motive_strength, unknown).
fuzzy_input(bilal_ahmed, access_strength, 7).
fuzzy_input(bilal_ahmed, presence_strength, 8).
fuzzy_input(bilal_ahmed, whereabouts_strength, 5).

fuzzy_input(zainab_shah, motive_strength, 7).
fuzzy_input(zainab_shah, access_strength, 2).
fuzzy_input(zainab_shah, presence_strength, 8).
fuzzy_input(zainab_shah, whereabouts_strength, 4).

fuzzy_input(usman_ali, motive_strength, 6).
fuzzy_input(usman_ali, access_strength, 8).
fuzzy_input(usman_ali, presence_strength, 1).
fuzzy_input(usman_ali, whereabouts_strength, 2).
