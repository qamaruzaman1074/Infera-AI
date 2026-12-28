% Load the case facts, inference rules, and explanation predicates.
:- ensure_loaded('facts.pl').
:- ensure_loaded('rules.pl').
:- ensure_loaded('explanation.pl').

% main/0 prints a useful overview. Use the individual predicates below for
% focused queries in the SWI-Prolog prompt.
main :-
    display_case_summary,
    list_suspects,
    display_all_results,
    format('~nTry: investigate(hamza_siddiqui).~n'),
    format('     find_rule_matches.~n'),
    format('     explain_suspect(ayesha_malik).~n').

display_case_summary :-
    crime_case(CaseId, Crime, _, Time, Weapon),
    case_victim(CaseId, Victim),
    person_name(Victim, VictimName),
    case_location_name(CaseId, LocationName),
    case_time_zone(CaseId, TimeZone),
    format('Infera AI - fictional investigation~n'),
    format('Case: ~w | ~w at ~s | ~w (~w) | weapon: ~w~n',
           [CaseId, Crime, LocationName, Time, TimeZone, Weapon]),
    format('Victim: ~s~n', [VictimName]).

list_suspects :-
    findall(Person, suspect(Person), Unsorted),
    sort(Unsorted, People),
    format('~nSuspects in this case:~n'),
    ( People = [] ->
        format('  No suspects are recorded.~n')
    ;
        forall(member(Person, People), print_suspect(Person))
    ).

print_suspect(Person) :-
    person_label(Person, Label),
    format('  - ~s (~w)~n', [Label, Person]).

% This is an investigation query, not an engine connection to the HTML page.
investigate(Person) :-
    explain_result(Person).

find_rule_matches :-
    findall(Person, matches_investigation_rule(Person), Unsorted),
    sort(Unsorted, People),
    format('~nSuspects matching the current rule (not a legal finding):~n'),
    ( People = [] ->
        format('  No suspect satisfies all rule conditions.~n')
    ;
        forall(member(Person, People), print_suspect(Person))
    ).

display_all_results :-
    findall(Person, suspect(Person), Unsorted),
    sort(Unsorted, People),
    ( People = [] ->
        format('~nNo investigation results: no suspects are recorded.~n')
    ;
        forall(member(Person, People), explain_result(Person))
    ).
