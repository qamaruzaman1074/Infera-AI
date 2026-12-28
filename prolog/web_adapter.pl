:- use_module(library(http/json)).
:- ensure_loaded('explanation.pl').

web_main :-
    json_read_dict(user_input, Request),
    ( valid_request(Request) ->
        setup_call_cleanup(
            assert_submission(Request),
            write_response,
            clear_submission
        )
    ;
        format(user_error, 'Invalid investigation request.~n', []),
        halt(2)
    ).

fixture_main :-
    crime_case(CaseId, CrimeType, _, CrimeTime, Weapon),
    case_victim(CaseId, Victim),
    person_name(Victim, VictimName),
    case_location_name(CaseId, Location),
    case_time_zone(CaseId, TimeZone),
    CrimeTime = date_time(Year, Month, Day, Hour, Minute),
    findall(Result,
            ( suspect(Person),
              fixture_result(Person, Result)
            ),
            Results),
    Case = _{
        case_id: CaseId,
        crime_type: CrimeType,
        location: Location,
        date_time: _{
            year: Year,
            month: Month,
            day: Day,
            hour: Hour,
            minute: Minute
        },
        time_zone: TimeZone,
        victim: VictimName,
        weapon: Weapon
    },
    json_write_dict(current_output, _{case: Case, results: Results}, [width(0)]),
    nl.

valid_request(Request) :-
    is_dict(Request),
    get_dict(case, Request, Case),
    valid_case(Case),
    get_dict(suspects, Request, Suspects),
    is_list(Suspects),
    length(Suspects, Count),
    between(1, 10, Count),
    maplist(valid_suspect, Suspects).

valid_case(Case) :-
    is_dict(Case),
    get_dict(type, Case, Type),
    memberchk(Type, ["burglary", "theft", "robbery", "assault", "arson", "other"]),
    get_dict(location, Case, Location),
    valid_text(Location, 1, 200),
    get_dict(date_time, Case, DateTime),
    is_dict(DateTime),
    get_dict(year, DateTime, Year),
    integer(Year),
    between(1900, 2200, Year),
    get_dict(month, DateTime, Month),
    integer(Month),
    between(1, 12, Month),
    get_dict(day, DateTime, Day),
    integer(Day),
    between(1, 31, Day),
    get_dict(hour, DateTime, Hour),
    integer(Hour),
    between(0, 23, Hour),
    get_dict(minute, DateTime, Minute),
    integer(Minute),
    between(0, 59, Minute),
    get_dict(weapon, Case, Weapon),
    valid_text(Weapon, 0, 120).

valid_suspect(Suspect) :-
    is_dict(Suspect),
    get_dict(name, Suspect, Name),
    valid_text(Name, 1, 120),
    get_dict(motive, Suspect, Motive),
    memberchk(Motive, ["yes", "no", "unknown"]),
    get_dict(means, Suspect, Means),
    memberchk(Means, ["yes", "no", "unknown"]),
    get_dict(opportunity, Suspect, Opportunity),
    memberchk(Opportunity, ["yes", "no", "unknown"]),
    get_dict(alibi, Suspect, Alibi),
    memberchk(Alibi, ["verified", "unverified", "not_provided"]),
    get_dict(fuzzy, Suspect, Fuzzy),
    valid_fuzzy_values(Fuzzy).

valid_fuzzy_values(Fuzzy) :-
    is_dict(Fuzzy),
    get_dict(motive_strength, Fuzzy, Motive),
    valid_fuzzy_value(Motive),
    get_dict(access_strength, Fuzzy, Access),
    valid_fuzzy_value(Access),
    get_dict(presence_strength, Fuzzy, Presence),
    valid_fuzzy_value(Presence),
    get_dict(whereabouts_strength, Fuzzy, Whereabouts),
    valid_fuzzy_value(Whereabouts).

valid_fuzzy_value(Value) :-
    Value == "unknown",
    !.
valid_fuzzy_value(Value) :-
    number(Value),
    Value >= 0,
    Value =< 10.

valid_text(Text, Minimum, Maximum) :-
    string(Text),
    string_length(Text, Length),
    between(Minimum, Maximum, Length).

assert_submission(Request) :-
    get_dict(case, Request, Case),
    get_dict(type, Case, Type),
    get_dict(location, Case, Location),
    get_dict(date_time, Case, DateTime),
    get_dict(year, DateTime, Year),
    get_dict(month, DateTime, Month),
    get_dict(day, DateTime, Day),
    get_dict(hour, DateTime, Hour),
    get_dict(minute, DateTime, Minute),
    get_dict(weapon, Case, Weapon),
    assertz(submitted_case(
        web_request,
        Type,
        Location,
        date_time(Year, Month, Day, Hour, Minute),
        Weapon
    )),
    get_dict(suspects, Request, Suspects),
    assert_suspects(Suspects, 1).

assert_suspects([], _).
assert_suspects([Suspect|Rest], Index) :-
    format(atom(Person), 'web_suspect_~d', [Index]),
    get_dict(name, Suspect, Name),
    get_dict(motive, Suspect, MotiveText),
    get_dict(means, Suspect, MeansText),
    get_dict(opportunity, Suspect, OpportunityText),
    get_dict(alibi, Suspect, AlibiText),
    get_dict(fuzzy, Suspect, Fuzzy),
    get_dict(motive_strength, Fuzzy, MotiveStrengthText),
    get_dict(access_strength, Fuzzy, AccessStrengthText),
    get_dict(presence_strength, Fuzzy, PresenceStrengthText),
    get_dict(whereabouts_strength, Fuzzy, WhereaboutsStrengthText),
    factor_value(MotiveText, Motive),
    factor_value(MeansText, Means),
    factor_value(OpportunityText, Opportunity),
    alibi_value(AlibiText, Alibi),
    fuzzy_value(MotiveStrengthText, MotiveStrength),
    fuzzy_value(AccessStrengthText, AccessStrength),
    fuzzy_value(PresenceStrengthText, PresenceStrength),
    fuzzy_value(WhereaboutsStrengthText, WhereaboutsStrength),
    assertz(submitted_suspect(web_request, Person, Name)),
    assertz(submitted_factor(web_request, Person, motive, Motive)),
    assertz(submitted_factor(web_request, Person, means, Means)),
    assertz(submitted_factor(web_request, Person, opportunity, Opportunity)),
    assertz(submitted_alibi(web_request, Person, Alibi)),
    assertz(submitted_fuzzy(web_request, Person, motive_strength, MotiveStrength)),
    assertz(submitted_fuzzy(web_request, Person, access_strength, AccessStrength)),
    assertz(submitted_fuzzy(web_request, Person, presence_strength, PresenceStrength)),
    assertz(submitted_fuzzy(web_request, Person, whereabouts_strength,
                           WhereaboutsStrength)),
    NextIndex is Index + 1,
    assert_suspects(Rest, NextIndex).

factor_value("yes", yes).
factor_value("no", no).
factor_value("unknown", unknown).

alibi_value("verified", verified).
alibi_value("unverified", unverified).
alibi_value("not_provided", not_provided).

fuzzy_value("unknown", unknown) :-
    !.
fuzzy_value(Value, Value) :-
    number(Value).

write_response :-
    findall(Result,
            ( submitted_suspect(web_request, Person, _),
              submitted_result(web_request, Person, Result)
            ),
            Results),
    json_write_dict(current_output, _{results: Results}, [width(0)]),
    nl.

clear_submission :-
    retractall(submitted_case(web_request, _, _, _, _)),
    retractall(submitted_suspect(web_request, _, _)),
    retractall(submitted_factor(web_request, _, _, _)),
    retractall(submitted_alibi(web_request, _, _)),
    retractall(submitted_fuzzy(web_request, _, _, _)).
