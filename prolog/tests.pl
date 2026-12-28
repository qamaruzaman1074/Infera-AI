:- use_module(library(plunit)).
:- ensure_loaded('main.pl').

:- begin_tests(infera_reasoning).

test(suspect_with_all_conditions_and_no_verified_alibi) :-
    qualifying_facts(hamza_siddiqui, BaseFacts),
    append(BaseFacts,
           [alibi_status(hamza_siddiqui, not_provided, no_statement_on_file)],
           Facts),
    with_isolated_facts(Facts, assertion(matches_investigation_rule(hamza_siddiqui))).

test(recorded_verified_alibi_prevents_rule_match) :-
    qualifying_facts(ayesha_malik, BaseFacts),
    append(BaseFacts,
           [alibi_status(ayesha_malik, verified, shop_register_and_witnesses)],
           Facts),
    with_isolated_facts(
        Facts,
        ( assertion(has_alibi(ayesha_malik)),
          assertion(\+ matches_investigation_rule(ayesha_malik))
        )
    ).

test(no_recorded_motive_prevents_rule_match) :-
    with_isolated_facts(
        [ case_suspect(case_2025_031, bilal_ahmed),
          weapon_access(bilal_ahmed, crowbar),
          scene_presence(bilal_ahmed,
                         shah_alam_market_warehouse,
                         date_time(2025, 11, 18, 21, 30))
        ],
        ( assertion(\+ motive(bilal_ahmed, _)),
          assertion(\+ matches_investigation_rule(bilal_ahmed))
        )
    ).

test(no_access_to_case_weapon_prevents_rule_match) :-
    with_isolated_facts(
        [ case_suspect(case_2025_031, zainab_shah),
          motive_fact(zainab_shah, unpaid_textile_invoice),
          weapon_access(zainab_shah, bolt_cutter),
          scene_presence(zainab_shah,
                         shah_alam_market_warehouse,
                         date_time(2025, 11, 18, 21, 30))
        ],
        ( assertion(weapon_access(zainab_shah, bolt_cutter)),
          assertion(\+ has_means(zainab_shah)),
          assertion(\+ matches_investigation_rule(zainab_shah))
        )
    ).

test(recorded_absence_prevents_rule_match) :-
    with_isolated_facts(
        [ case_suspect(case_2025_031, usman_ali),
          motive_fact(usman_ali, personal_loan_arrears),
          weapon_access(usman_ali, crowbar),
          scene_absence(usman_ali, case_2025_031, market_entry_camera_log)
        ],
        ( assertion(scene_absence(usman_ali,
                                  case_2025_031,
                                  market_entry_camera_log)),
          assertion(\+ was_at_scene(usman_ali)),
          assertion(\+ matches_investigation_rule(usman_ali))
        )
    ).

test(no_qualifying_suspect) :-
    with_isolated_facts(
        [],
        ( findall(Person, matches_investigation_rule(Person), Matches),
          assertion(Matches == [])
        )
    ).

test(multiple_qualifying_suspects) :-
    qualifying_facts(hamza_siddiqui, HamzaFacts),
    qualifying_facts(test_hassan, HassanFacts),
    append(HamzaFacts, HassanFacts, BaseFacts),
    append(BaseFacts,
           [ alibi_status(hamza_siddiqui, not_provided, no_statement_on_file),
             alibi_status(test_hassan, not_provided, no_statement_on_file)
           ],
           Facts),
    with_isolated_facts(
        Facts,
        ( setof(Person, matches_investigation_rule(Person), People),
          assertion(People == [hamza_siddiqui, test_hassan])
        )
    ).

test(missing_alibi_is_not_proof_that_an_alibi_is_false) :-
    qualifying_facts(test_noor, Facts),
    with_isolated_facts(
        Facts,
        (         assertion(matches_investigation_rule(test_noor)),
          assertion(\+ has_alibi(test_noor)),
          assertion(\+ alibi_status(test_noor, _, _))
        )
    ).

test(fuzzy_strong_concern_rule_returns_score_and_explanation) :-
    fuzzy_assessment(9, 9, 9, 1, Result),
    get_dict(status, Result, "scored"),
    get_dict(label, Result, "High"),
    get_dict(score, Result, Score),
    assertion(Score >= 0),
    assertion(Score =< 100),
    get_dict(rules_fired, Result, Rules),
    assertion(member(
        _{
            name: "Strong reason, item access, and location evidence with little whereabouts support",
            activation: 1.0
        },
        Rules
    )).

test(fuzzy_balanced_ratings_produce_medium_label) :-
    fuzzy_assessment(5, 5, 5, 5, Result),
    get_dict(status, Result, "scored"),
    get_dict(label, Result, "Medium").

test(fuzzy_confirmed_whereabouts_reduce_score) :-
    fuzzy_assessment(9, 9, 9, 10, Result),
    get_dict(status, Result, "scored"),
    get_dict(label, Result, "Low").

test(fuzzy_borderline_values_use_explained_fallback_rule) :-
    fuzzy_assessment(5, 8, 8, 5, Result),
    get_dict(status, Result, "scored"),
    get_dict(rules_fired, Result, Rules),
    assertion(member(
        _{
            name: "Mixed ratings do not strongly support a high or low result",
            activation: 1.0
        },
        Rules
    )).

test(fuzzy_boundary_rating_combinations_return_valid_scores) :-
    forall(
        ( member(Motive, [0, 5, 10]),
          member(Access, [0, 5, 10]),
          member(Presence, [0, 5, 10]),
          member(Whereabouts, [0, 5, 10])
        ),
        ( fuzzy_assessment(Motive, Access, Presence, Whereabouts, Result),
          get_dict(status, Result, "scored"),
          get_dict(score, Result, Score),
          number(Score),
          Score >= 0,
          Score =< 100
        )
    ).

test(unknown_fuzzy_input_is_not_zero_and_prevents_score) :-
    fuzzy_assessment(9, 9, 9, unknown, Result),
    get_dict(status, Result, "insufficient_information"),
    get_dict(label, Result, "Unknown"),
    get_dict(missing_inputs, Result, Missing),
    assertion(Missing == ["Confirmation of whereabouts"]),
    assertion(\+ get_dict(score, Result, _)),
    assertion(\+ get_dict(rules_fired, Result, [_|_])).

test(fuzzy_input_memberships_overlap) :-
    fuzzy_membership(low, 3.5, Low),
    fuzzy_membership(medium, 3.5, Medium),
    assertion(Low > 0),
    assertion(Medium > 0),
    assertion(Low < 1),
    assertion(Medium < 1).

:- end_tests(infera_reasoning).

qualifying_facts(Person,
                 [ case_suspect(case_2025_031, Person),
                   motive_fact(Person, supplier_payment_dispute),
                   weapon_access(Person, crowbar),
                   scene_presence(Person,
                                  shah_alam_market_warehouse,
                                  date_time(2025, 11, 18, 21, 30))
                 ]).

% Give every test a private dynamic fact set and restore the original case
% facts on success, failure, or exception.
:- meta_predicate with_isolated_facts(+, 0).

with_isolated_facts(Facts, Goal) :-
    setup_call_cleanup(
        snapshot_dynamic_facts(Snapshot),
        ( clear_dynamic_facts,
          maplist(assert_user_fact, Facts),
          call(Goal)
        ),
        restore_dynamic_facts(Snapshot)
    ).

snapshot_dynamic_facts(
    snapshot(Suspects, Motives, Weapons, Presences, Absences, Alibis)
) :-
    findall(case_suspect(CaseId, Person),
            user:case_suspect(CaseId, Person),
            Suspects),
    findall(motive_fact(Person, Motive),
            user:motive_fact(Person, Motive),
            Motives),
    findall(weapon_access(Person, Weapon),
            user:weapon_access(Person, Weapon),
            Weapons),
    findall(scene_presence(Person, Location, Time),
            user:scene_presence(Person, Location, Time),
            Presences),
    findall(scene_absence(Person, CaseId, Evidence),
            user:scene_absence(Person, CaseId, Evidence),
            Absences),
    findall(alibi_status(Person, Status, Record),
            user:alibi_status(Person, Status, Record),
            Alibis).

clear_dynamic_facts :-
    user:retractall(case_suspect(_, _)),
    user:retractall(motive_fact(_, _)),
    user:retractall(weapon_access(_, _)),
    user:retractall(scene_presence(_, _, _)),
    user:retractall(scene_absence(_, _, _)),
    user:retractall(alibi_status(_, _, _)).

restore_dynamic_facts(
    snapshot(Suspects, Motives, Weapons, Presences, Absences, Alibis)
) :-
    clear_dynamic_facts,
    append([Suspects, Motives, Weapons, Presences, Absences, Alibis], Facts),
    maplist(assert_user_fact, Facts).

assert_user_fact(Fact) :-
    assertz(user:Fact).
