:- dynamic submitted_fuzzy/4.

% Fuzzy sets use 0..10 inputs. Low and high are shoulder sets; medium is
% triangular. These overlapping sets let nearby ratings contribute together.
fuzzy_membership(low, Value, 1.0) :-
    Value =< 2,
    !.
fuzzy_membership(low, Value, 0.0) :-
    Value >= 5,
    !.
fuzzy_membership(low, Value, Membership) :-
    Membership is (5 - Value) / 3.

fuzzy_membership(medium, Value, 0.0) :-
    (Value =< 2 ; Value >= 8),
    !.
fuzzy_membership(medium, 5, 1.0) :-
    !.
fuzzy_membership(medium, Value, Membership) :-
    Value < 5,
    !,
    Membership is (Value - 2) / 3.
fuzzy_membership(medium, Value, Membership) :-
    Membership is (8 - Value) / 3.

fuzzy_membership(high, Value, 0.0) :-
    Value =< 5,
    !.
fuzzy_membership(high, Value, 1.0) :-
    Value >= 8,
    !.
fuzzy_membership(high, Value, Membership) :-
    Membership is (Value - 5) / 3.

% A missing rating remains unknown. A score is only calculated when all four
% ratings are present, so unknown is never converted to zero.
fuzzy_assessment(Motive, Access, Presence, Whereabouts, Result) :-
    missing_fuzzy_inputs(Motive, Access, Presence, Whereabouts, Missing),
    ( Missing \= [] ->
        Result = _{
            status: "insufficient_information",
            label: "Unknown",
            missing_inputs: Missing,
            rules_fired: []
        }
    ;
        input_memberships(Motive, MotiveLow, MotiveMedium, MotiveHigh),
        input_memberships(Access, AccessLow, AccessMedium, AccessHigh),
        input_memberships(Presence, PresenceLow, PresenceMedium, PresenceHigh),
        input_memberships(Whereabouts, WhereaboutsLow, WhereaboutsMedium,
                          WhereaboutsHigh),
        fuzzy_rules(MotiveLow, MotiveMedium, MotiveHigh,
                    AccessLow, AccessMedium, AccessHigh,
                    PresenceLow, PresenceMedium, PresenceHigh,
                    WhereaboutsLow, WhereaboutsMedium, WhereaboutsHigh,
                    Rules),
        defuzzify(Rules, Score),
        score_label(Score, Label),
        Result = _{
            status: "scored",
            score: Score,
            label: Label,
            missing_inputs: [],
            rules_fired: Rules
        }
    ).

missing_fuzzy_inputs(Motive, Access, Presence, Whereabouts, Missing) :-
    findall(Label,
            ( member(Value-Label,
                     [Motive-"Possible reason strength",
                      Access-"Access to the item",
                      Presence-"Evidence of presence at the location",
                      Whereabouts-"Confirmation of whereabouts"]),
              Value == unknown
            ),
            Missing).

input_memberships(Value, Low, Medium, High) :-
    number(Value),
    Value >= 0,
    Value =< 10,
    fuzzy_membership(low, Value, Low),
    fuzzy_membership(medium, Value, Medium),
    fuzzy_membership(high, Value, High).

% Each AND rule fires at the minimum membership. The OR rule fires at the
% maximum membership. Rule activations clip their output fuzzy set.
fuzzy_rules(ML, MM, MH, AL, AM, AH, PL, PM, PH, WL, WM, WH, Rules) :-
    minimum([MH, AH, PH, WL], HighConcern),
    minimum([MM, AH, PH, WL], ModerateConcern),
    minimum([MH, AH, PH, WM], SomeConcern),
    minimum([MM, AM, PM, WM], BalancedConcern),
    maximum([ML, AL, PL, WH], LimitedConcern),
    maximum([ML, MM, MH], MotiveStrongest),
    maximum([AL, AM, AH], AccessStrongest),
    maximum([PL, PM, PH], PresenceStrongest),
    maximum([WL, WM, WH], WhereaboutsStrongest),
    minimum([MotiveStrongest, AccessStrongest,
             PresenceStrongest, WhereaboutsStrongest],
            MixedRatingsStrength),
    findall(_{name: Name, activation: Strength},
            ( candidate_rule(Name, Consequent, Strength,
                             HighConcern, ModerateConcern, SomeConcern,
                             BalancedConcern, LimitedConcern,
                             MixedRatingsStrength),
              Strength > 0,
              output_rule(Name, Consequent)
            ),
            ActiveRules),
    ( ActiveRules = [] ->
        Rules = [_{name: "Mixed ratings do not strongly support a high or low result",
                   activation: MixedRatingsStrength}]
    ;
        Rules = ActiveRules
    ).

candidate_rule("Strong reason, item access, and location evidence with little whereabouts support",
               high, Strength, Strength, _, _, _, _, _).
candidate_rule("Some support for a reason, item access, and location presence with little whereabouts support",
               medium, Strength, _, Strength, _, _, _, _).
candidate_rule("Strong reason and item access with location evidence and partly confirmed whereabouts",
               medium, Strength, _, _, Strength, _, _, _).
candidate_rule("Moderate support across all four areas",
               medium, Strength, _, _, _, Strength, _, _).
candidate_rule("Limited concern when a key factor is low or whereabouts are strongly confirmed",
               low, Strength, _, _, _, _, Strength, _).

output_rule("Strong reason, item access, and location evidence with little whereabouts support",
            high).
output_rule("Some support for a reason, item access, and location presence with little whereabouts support",
            medium).
output_rule("Strong reason and item access with location evidence and partly confirmed whereabouts",
            medium).
output_rule("Moderate support across all four areas", medium).
output_rule("Limited concern when a key factor is low or whereabouts are strongly confirmed",
            low).
output_rule("Mixed ratings do not strongly support a high or low result",
            medium).

minimum([Value], Value).
minimum([First, Second|Rest], Minimum) :-
    (First =< Second -> Next = First ; Next = Second),
    minimum([Next|Rest], Minimum).

maximum([Value], Value).
maximum([First, Second|Rest], Maximum) :-
    (First >= Second -> Next = First ; Next = Second),
    maximum([Next|Rest], Maximum).

output_membership(low, Value, 1.0) :-
    Value =< 20,
    !.
output_membership(low, Value, 0.0) :-
    Value >= 50,
    !.
output_membership(low, Value, Membership) :-
    Membership is (50 - Value) / 30.

output_membership(medium, Value, 0.0) :-
    (Value =< 20 ; Value >= 80),
    !.
output_membership(medium, 50, 1.0) :-
    !.
output_membership(medium, Value, Membership) :-
    Value < 50,
    !,
    Membership is (Value - 20) / 30.
output_membership(medium, Value, Membership) :-
    Membership is (80 - Value) / 30.

output_membership(high, Value, 0.0) :-
    Value =< 50,
    !.
output_membership(high, Value, 1.0) :-
    Value >= 80,
    !.
output_membership(high, Value, Membership) :-
    Membership is (Value - 50) / 30.

defuzzify(Rules, Score) :-
    findall(Value-Membership,
            ( between(0, 100, Value),
              aggregated_membership(Rules, Value, Membership)
            ),
            Samples),
    weighted_total(Samples, Numerator, Denominator),
    Denominator > 0,
    Score is Numerator / Denominator.

aggregated_membership(Rules, Value, Membership) :-
    findall(Clipped,
            ( member(Rule, Rules),
              get_dict(name, Rule, Name),
              get_dict(activation, Rule, Activation),
              output_rule(Name, Consequent),
              output_membership(Consequent, Value, OutputMembership),
              minimum([Activation, OutputMembership], Clipped)
            ),
            Contributions),
    maximum(Contributions, Membership).

weighted_total([], 0, 0).
weighted_total([Value-Membership|Rest], Numerator, Denominator) :-
    weighted_total(Rest, RestNumerator, RestDenominator),
    Numerator is RestNumerator + Value * Membership,
    Denominator is RestDenominator + Membership.

score_label(Score, "Low") :-
    Score < 40,
    !.
score_label(Score, "Medium") :-
    Score < 70,
    !.
score_label(_, "High").

submitted_fuzzy_assessment(CaseId, Person, Result) :-
    submitted_fuzzy(CaseId, Person, motive_strength, Motive),
    submitted_fuzzy(CaseId, Person, access_strength, Access),
    submitted_fuzzy(CaseId, Person, presence_strength, Presence),
    submitted_fuzzy(CaseId, Person, whereabouts_strength, Whereabouts),
    fuzzy_assessment(Motive, Access, Presence, Whereabouts, Result).

fixture_fuzzy_assessment(Person, Result) :-
    fixture_fuzzy_value(Person, motive_strength, Motive),
    fixture_fuzzy_value(Person, access_strength, Access),
    fixture_fuzzy_value(Person, presence_strength, Presence),
    fixture_fuzzy_value(Person, whereabouts_strength, Whereabouts),
    fuzzy_assessment(Motive, Access, Presence, Whereabouts, Result).

fixture_fuzzy_value(Person, Factor, Value) :-
    fuzzy_input(Person, Factor, Value),
    !.
fixture_fuzzy_value(_, _, unknown).
