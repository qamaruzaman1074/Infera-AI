:- ensure_loaded('facts.pl').

% Backward chaining starts with a query and works backward through rules to
% find facts that can support it.
suspect(Person) :-
    case_suspect(CaseId, Person),
    crime_case(CaseId, _, _, _, _).

motive(Person, Reason) :-
    motive_fact(Person, Reason).

case_weapon(Weapon) :-
    crime_case(_, _, _, _, Weapon).

case_scene(Location, Time) :-
    crime_case(_, _, Location, Time, _).

% Means requires access to the weapon recorded for this crime, not just any
% weapon.
has_means(Person) :-
    case_weapon(Weapon),
    weapon_access(Person, Weapon).

% Opportunity requires a presence record at both the crime location and time.
was_at_scene(Person) :-
    case_scene(Location, Time),
    scene_presence(Person, Location, Time).

% An alibi is established only when a record explicitly marks it verified.
has_alibi(Person) :-
    alibi_status(Person, verified, _).

% This rule is a lead-generation rule for the fictional exercise, not a legal
% finding. \+/1 is negation as failure: it means no verified alibi is provable
% from the current knowledge base, not that an alibi is proven false.
matches_investigation_rule(Person) :-
    suspect(Person),
    motive(Person, _),
    has_means(Person),
    was_at_scene(Person),
    \+ has_alibi(Person).

% Submitted investigations use request-scoped facts so web input cannot mix
% with the bundled case facts above. The existing
% matches_investigation_rule/1 rule is unchanged.
:- dynamic submitted_case/5,
           submitted_suspect/3,
           submitted_factor/4,
           submitted_alibi/3.

% A submitted means answer only counts when a relevant weapon was supplied.
submitted_factor_status(CaseId, Person, means, unknown) :-
    submitted_factor(CaseId, Person, means, yes),
    submitted_case(CaseId, _, _, _, ""),
    !.
submitted_factor_status(CaseId, Person, Factor, Status) :-
    submitted_factor(CaseId, Person, Factor, Status),
    \+ ( Factor == means,
         Status == yes,
         submitted_case(CaseId, _, _, _, "")
       ).

% This request-scoped rule applies the same five conditions as
% matches_investigation_rule/1:
% suspect, motive, means, opportunity, and no provable verified alibi.
matches_investigation_rule_for(CaseId, Person) :-
    submitted_suspect(CaseId, Person, _),
    submitted_factor_status(CaseId, Person, motive, yes),
    submitted_factor_status(CaseId, Person, means, yes),
    submitted_factor_status(CaseId, Person, opportunity, yes),
    \+ submitted_alibi(CaseId, Person, verified).

submitted_assessment(CaseId, Person, matches_rule) :-
    matches_investigation_rule_for(CaseId, Person),
    !.
submitted_assessment(CaseId, Person, does_not_match) :-
    ( submitted_factor_status(CaseId, Person, motive, no)
    ; submitted_factor_status(CaseId, Person, means, no)
    ; submitted_factor_status(CaseId, Person, opportunity, no)
    ; submitted_alibi(CaseId, Person, verified)
    ),
    !.
submitted_assessment(_, _, insufficient_information).
