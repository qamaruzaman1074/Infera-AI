:- ensure_loaded('rules.pl').
:- ensure_loaded('fuzzy.pl').

explain_suspect(Person) :-
    explain_result(Person).

explain_result(Person) :-
    person_label(Person, Label),
    format('~nInvestigation result: ~s (~w)~n', [Label, Person]),
    ( suspect(Person) ->
        explain_motive(Person),
        explain_means(Person),
        explain_opportunity(Person),
        explain_alibi(Person),
        ( matches_investigation_rule(Person) ->
            explain_rule_match(Person)
        ;
            explain_no_rule_match(Person)
        )
    ;
        format('  Suspect status: this person is not listed for the case.~n'),
        explain_no_rule_match(Person)
    ).

explain_motive(Person) :-
    findall(Reason, motive(Person, Reason), Reasons),
    ( Reasons = [] ->
        format('  Possible reason: none is recorded in the case facts.~n')
    ;
        format('  Possible reason: recorded as ~w.~n', [Reasons])
    ).

explain_means(Person) :-
    findall(Weapon, (weapon_access(Person, Weapon), case_weapon(Weapon)), CaseWeapons),
    findall(Weapon, case_weapon(Weapon), CrimeWeapons),
    ( CaseWeapons \= [] ->
        format('  Access to the required item: access is recorded (~w).~n',
               [CaseWeapons])
    ;
        findall(Weapon, weapon_access(Person, Weapon), KnownAccess),
        ( KnownAccess = [] ->
            format('  Access to the required item: no access is recorded.~n')
        ;
            format('  Access to the required item: access to ~w is recorded, but not to the item(s) involved (~w).~n',
                   [KnownAccess, CrimeWeapons])
        )
    ).

explain_opportunity(Person) :-
    crime_case(CaseId, _, _, CrimeTime, _),
    case_location_name(CaseId, LocationName),
    ( was_at_scene(Person) ->
        format('  Presence at the location: presence at ~s at ~w is recorded.~n',
               [LocationName, CrimeTime])
    ;
        ( scene_absence(Person, CaseId, Evidence) ->
            format('  Presence at the location: records show the person was elsewhere for ~w (~w).~n',
                   [CaseId, Evidence])
        ;
            findall(Location-Time,
                    scene_presence(Person, Location, Time),
                    OtherPresence),
            ( OtherPresence = [] ->
                format('  Presence at the location: no matching presence is recorded.~n')
            ;
                format('  Presence at the location: presence is recorded elsewhere or at another time (~w), not at ~s at ~w.~n',
                       [OtherPresence, LocationName, CrimeTime])
            )
        )
    ).

explain_alibi(Person) :-
    findall(Status-Record, alibi_status(Person, Status, Record), Records),
    ( member(verified-Record, Records) ->
        format('  Whereabouts: confirmed by the recorded information (~w).~n', [Record])
    ; member(unverified-Record, Records) ->
        format('  Whereabouts: information is recorded but not confirmed (~w).~n',
               [Record])
    ; member(contradicted-Record, Records) ->
        format('  Whereabouts: conflicting information is recorded (~w); this does not count as confirmation.~n',
               [Record])
    ; member(not_provided-Record, Records) ->
        format('  Whereabouts: no information was provided (~w). This does not prove where the person was.~n',
               [Record])
    ; Records = [] ->
        format('  Whereabouts: no information is recorded. This does not prove where the person was.~n')
    ;
        format('  Whereabouts: recorded status information is ~w; none is confirmed.~n',
               [Records])
    ).

explain_rule_match(Person) :-
    ( matches_investigation_rule(Person) ->
        format('  Rule result: all required conditions are satisfied; this person matches the current suspect rule.~n'),
        format('  The rule found no confirmed whereabouts in these details. This does not prove where the person was.~n')
    ;
        explain_no_rule_match(Person)
    ).

explain_no_rule_match(Person) :-
    findall(Condition, unmet_condition(Person, Condition), Conditions),
    ( Conditions = [] ->
        format('  Rule result: no failed condition was found. Review the stored facts and rules for consistency.~n')
    ;
        format('  Rule result: the current suspect rule is not satisfied because:~n'),
        maplist(print_unmet_condition, Conditions)
    ).

unmet_condition(Person, not_a_case_suspect) :-
    \+ suspect(Person).
unmet_condition(Person, no_established_motive) :-
    \+ motive(Person, _).
unmet_condition(Person, no_access_to_case_weapon) :-
    \+ has_means(Person).
unmet_condition(Person, no_matching_scene_presence) :-
    \+ was_at_scene(Person).
unmet_condition(Person, verified_alibi) :-
    has_alibi(Person).

print_unmet_condition(not_a_case_suspect) :-
    format('    - Person is not listed as a suspect in this case.~n').
print_unmet_condition(no_established_motive) :-
    format('    - No possible reason is established by the recorded facts.~n').
print_unmet_condition(no_access_to_case_weapon) :-
    format('    - Access to the required item is not established.~n').
print_unmet_condition(no_matching_scene_presence) :-
    format('    - Presence at the location and time is not established.~n').
print_unmet_condition(verified_alibi) :-
    format('    - Confirmed whereabouts are recorded.~n').

person_label(Person, Label) :-
    ( person_name(Person, Label) ->
        true
    ;
        atom_string(Person, Label)
    ).

submitted_result(CaseId, Person, Result) :-
    submitted_suspect(CaseId, Person, Name),
    submitted_factor_status(CaseId, Person, motive, Motive),
    submitted_factor_status(CaseId, Person, means, Means),
    submitted_factor_status(CaseId, Person, opportunity, Opportunity),
    submitted_alibi(CaseId, Person, Alibi),
    submitted_assessment(CaseId, Person, Assessment),
    satisfied_conditions(CaseId, Person, Satisfied),
    missing_conditions(CaseId, Person, Missing),
    unmet_conditions(CaseId, Person, Unmet),
    submitted_fuzzy_assessment(CaseId, Person, Fuzzy),
    submitted_explanation(Assessment, Missing, Unmet, Explanation),
    ( Assessment = matches_rule -> RuleMatches = true ; RuleMatches = false ),
    Result = _{
        name: Name,
        motive: Motive,
        means: Means,
        opportunity: Opportunity,
        alibi: Alibi,
        assessment: Assessment,
        rule_matches: RuleMatches,
        satisfied_conditions: Satisfied,
        missing_conditions: Missing,
        not_satisfied_conditions: Unmet,
        fuzzy: Fuzzy,
        explanation: Explanation
    }.

satisfied_conditions(CaseId, Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              submitted_factor_status(CaseId, Person, Factor, yes),
              factor_label(Factor, Label)
            ),
            Conditions).

missing_conditions(CaseId, Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              submitted_factor_status(CaseId, Person, Factor, unknown),
              factor_label(Factor, Label)
            ),
            Conditions).

unmet_conditions(CaseId, Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              submitted_factor_status(CaseId, Person, Factor, no),
              factor_label(Factor, Label)
            ),
            FactorConditions),
    ( submitted_alibi(CaseId, Person, verified) ->
        append(FactorConditions, ["Confirmed whereabouts recorded"], Conditions)
    ;
        Conditions = FactorConditions
    ).

factor_label(motive, "Possible reason").
factor_label(means, "Access to the required item").
factor_label(opportunity, "Presence at the location").

submitted_explanation(matches_rule, _, _, Explanation) :-
    Explanation = "The details entered meet the positive parts of the rule. Prolog could not establish confirmed whereabouts from these details. That does not prove where the person was, and it is not a finding of guilt.".
submitted_explanation(does_not_match, _, Unmet, Explanation) :-
    atomic_list_concat(Unmet, "; ", Reasons),
    format(string(Explanation),
           "The investigation rule does not match because ~s. This is not a finding of guilt.",
           [Reasons]).
submitted_explanation(insufficient_information, Missing, _, Explanation) :-
    atomic_list_concat(Missing, ", ", MissingText),
    ( MissingText = "" ->
        Explanation = "There is not enough information to check every part of the investigation rule."
    ;
        format(string(Explanation),
               "More information is needed to establish: ~s. Unknown details are not treated as false.",
               [MissingText])
    ).

fixture_result(Person, Result) :-
    suspect(Person),
    person_name(Person, Name),
    fixture_factor_status(Person, motive, Motive),
    fixture_factor_status(Person, means, Means),
    fixture_factor_status(Person, opportunity, Opportunity),
    fixture_alibi_status(Person, Alibi),
    fixture_assessment(Person, Assessment),
    fixture_satisfied_conditions(Person, Satisfied),
    fixture_missing_conditions(Person, Missing),
    fixture_unmet_conditions(Person, Unmet),
    fixture_fuzzy_assessment(Person, Fuzzy),
    fixture_explanation(Assessment, Missing, Unmet, Explanation),
    ( Assessment = matches_rule -> RuleMatches = true ; RuleMatches = false ),
    Result = _{
        name: Name,
        motive: Motive,
        means: Means,
        opportunity: Opportunity,
        alibi: Alibi,
        assessment: Assessment,
        rule_matches: RuleMatches,
        satisfied_conditions: Satisfied,
        missing_conditions: Missing,
        not_satisfied_conditions: Unmet,
        fuzzy: Fuzzy,
        explanation: Explanation
    }.

fixture_factor_status(Person, motive, yes) :-
    motive(Person, _),
    !.
fixture_factor_status(Person, motive, unknown) :-
    \+ motive(Person, _).
fixture_factor_status(Person, means, yes) :-
    has_means(Person),
    !.
fixture_factor_status(Person, means, no) :-
    \+ has_means(Person),
    weapon_access(Person, AccessWeapon),
    case_weapon(CaseWeapon),
    AccessWeapon \= CaseWeapon,
    !.
fixture_factor_status(Person, means, unknown) :-
    \+ has_means(Person),
    \+ ( weapon_access(Person, AccessWeapon),
         case_weapon(CaseWeapon),
         AccessWeapon \= CaseWeapon
       ).
fixture_factor_status(Person, opportunity, yes) :-
    was_at_scene(Person),
    !.
fixture_factor_status(Person, opportunity, no) :-
    \+ was_at_scene(Person),
    crime_case(CaseId, _, _, _, _),
    scene_absence(Person, CaseId, _),
    !.
fixture_factor_status(Person, opportunity, unknown) :-
    \+ was_at_scene(Person),
    \+ ( crime_case(CaseId, _, _, _, _),
         scene_absence(Person, CaseId, _)
       ).

fixture_alibi_status(Person, verified) :-
    alibi_status(Person, verified, _),
    !.
fixture_alibi_status(Person, unverified) :-
    alibi_status(Person, unverified, _),
    !.
fixture_alibi_status(Person, not_provided) :-
    alibi_status(Person, not_provided, _),
    !.
fixture_alibi_status(Person, contradicted) :-
    alibi_status(Person, contradicted, _),
    !.
fixture_alibi_status(_, unknown).

fixture_assessment(Person, matches_rule) :-
    matches_investigation_rule(Person),
    !.
fixture_assessment(Person, does_not_match) :-
    ( fixture_factor_status(Person, motive, no)
    ; fixture_factor_status(Person, means, no)
    ; fixture_factor_status(Person, opportunity, no)
    ; has_alibi(Person)
    ),
    !.
fixture_assessment(_, insufficient_information).

fixture_satisfied_conditions(Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              fixture_factor_status(Person, Factor, yes),
              factor_label(Factor, Label)
            ),
            Conditions).

fixture_missing_conditions(Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              fixture_factor_status(Person, Factor, unknown),
              factor_label(Factor, Label)
            ),
            Conditions).

fixture_unmet_conditions(Person, Conditions) :-
    findall(Label,
            ( member(Factor, [motive, means, opportunity]),
              fixture_factor_status(Person, Factor, no),
              factor_label(Factor, Label)
            ),
            FactorConditions),
    ( has_alibi(Person) ->
        append(FactorConditions, ["Confirmed whereabouts recorded"], Conditions)
    ;
        Conditions = FactorConditions
    ).

fixture_explanation(matches_rule, _, _, Explanation) :-
    Explanation = "The fictional case details meet the positive parts of the investigation rule. No confirmed whereabouts are established by these details. That does not prove where the person was, and it is not a finding of guilt.".
fixture_explanation(does_not_match, _, Unmet, Explanation) :-
    atomic_list_concat(Unmet, "; ", Reasons),
    format(string(Explanation),
           "The fictional case does not match the investigation rule because ~s. This is not a finding of guilt.",
           [Reasons]).
fixture_explanation(insufficient_information, Missing, _, Explanation) :-
    atomic_list_concat(Missing, ", ", MissingText),
    format(string(Explanation),
           "The fictional case does not establish ~s. This is not enough information, not evidence that the detail is false.",
           [MissingText]).
