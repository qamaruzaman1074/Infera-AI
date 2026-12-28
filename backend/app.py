"""Local Flask application for the Infera AI investigation demonstration."""

import hmac
import json
import math
import secrets
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

from flask import (
    Flask,
    abort,
    jsonify,
    render_template,
    request,
    send_from_directory,
    session,
)


PROJECT_ROOT = Path(__file__).resolve().parent.parent
FRONTEND_DIR = PROJECT_ROOT / "frontend"
ASSETS_DIR = FRONTEND_DIR / "assets"
PROLOG_DIR = PROJECT_ROOT / "prolog"
PROLOG_ADAPTER = PROLOG_DIR / "web_adapter.pl"


def _find_prolog_executable():
    discovered = shutil.which("swipl") or shutil.which("swipl.exe")
    if discovered:
        return Path(discovered)

    windows_executable = Path(r"C:\Program Files\swipl\bin\swipl.exe")
    return windows_executable if windows_executable.is_file() else Path("swipl")


PROLOG_EXECUTABLE = _find_prolog_executable()
MAX_SUSPECTS = 10
PROLOG_TIMEOUT_SECONDS = 10
FUZZY_INPUTS = (
    "motive_strength",
    "access_strength",
    "presence_strength",
    "whereabouts_strength",
)

CRIME_TYPES = {
    "burglary": "Burglary",
    "theft": "Theft",
    "robbery": "Robbery",
    "assault": "Assault",
    "arson": "Arson",
    "other": "Other",
}
FACTOR_OPTIONS = ("unknown", "yes", "no")
ALIBI_OPTIONS = ("not_provided", "verified", "unverified")
STATUS_LABELS = {
    "yes": "Yes",
    "no": "No",
    "unknown": "Unknown",
    "verified": "Confirmed whereabouts",
    "unverified": "Unconfirmed whereabouts",
    "not_provided": "No details provided",
    "contradicted": "Conflicting reports",
}
ASSESSMENT_LABELS = {
    "matches_rule": "Matches the investigation rule",
    "does_not_match": "Does not match the investigation rule",
    "insufficient_information": "Not enough information",
}

app = Flask(__name__, template_folder=str(FRONTEND_DIR), static_folder=None)
# Only the CSRF token is stored in Flask's signed session cookie; submissions
# and investigation results are not saved between requests.
app.secret_key = secrets.token_urlsafe(32)
app.config.update(
    MAX_CONTENT_LENGTH=16 * 1024,
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
)


class PrologExecutionError(RuntimeError):
    """Raised when SWI-Prolog cannot return a valid investigation response."""


def _blank_suspect():
    return {
        "name": "",
        "motive": "unknown",
        "means": "unknown",
        "opportunity": "unknown",
        "alibi": "not_provided",
        "fuzzy": {factor: "" for factor in FUZZY_INPUTS},
    }


def _read_row_count(form):
    raw_count = form.get("suspect_count", "1")
    try:
        count = int(raw_count)
    except (TypeError, ValueError):
        return None
    if not 1 <= count <= MAX_SUSPECTS:
        return None
    return count


def _read_form_state(form, row_count=None):
    """Read bounded form fields without treating them as Prolog syntax."""
    crime_type = form.get("crime_type", "")
    submitted_date = form.get("crime_date")
    submitted_time = form.get("crime_time")
    if submitted_date is not None or submitted_time is not None:
        crime_date = (submitted_date or "").strip()
        crime_time = (submitted_time or "").strip()
        date_time = (
            f"{crime_date}T{crime_time}" if crime_date and crime_time else ""
        )
    else:
        date_time = form.get("date_time", "").strip()
        if "T" in date_time:
            crime_date, crime_time = date_time.split("T", 1)
        else:
            crime_date, crime_time = "", ""

    crime = {
        "crime_type": crime_type if crime_type in CRIME_TYPES else "",
        "location": form.get("location", "").strip(),
        "date": crime_date,
        "time": crime_time,
        "date_time": date_time,
        "weapon": form.get("weapon", "").strip(),
    }

    if row_count is None:
        row_count = _read_row_count(form) or 1

    suspects = []
    for index in range(row_count):
        suspect = {
            "name": form.get(f"suspect_name[{index}]", "").strip(),
            "motive": form.get(f"motive[{index}]", "unknown"),
            "means": form.get(f"means[{index}]", "unknown"),
            "opportunity": form.get(f"opportunity[{index}]", "unknown"),
            "alibi": form.get(f"alibi[{index}]", "not_provided"),
            "fuzzy": {
                factor: form.get(f"fuzzy_{factor}[{index}]", "").strip()
                for factor in FUZZY_INPUTS
            },
        }
        suspects.append(suspect)

    return crime, suspects


def _validate_text(value, label, maximum, errors, required=False):
    if required and not value:
        errors.append(f"{label} is required.")
    if len(value) > maximum:
        errors.append(f"{label} must be {maximum} characters or fewer.")
    if any(ord(character) < 32 and character not in "\t" for character in value):
        errors.append(f"{label} contains an unsupported control character.")


def _validate_submission(crime, suspects):
    errors = []
    if crime["crime_type"] not in CRIME_TYPES:
        errors.append("Choose a crime type.")

    _validate_text(crime["location"], "Crime location", 200, errors, required=True)
    _validate_text(crime["weapon"], "Weapon involved", 120, errors)

    if not crime["date"]:
        errors.append("Crime date is required.")
    if not crime["time"]:
        errors.append("Crime time is required.")

    if crime["date"] and crime["time"]:
        try:
            parsed_datetime = datetime.fromisoformat(crime["date_time"])
            if parsed_datetime.tzinfo is not None:
                errors.append("Enter the crime time as a local date and time.")
            if not 1900 <= parsed_datetime.year <= 2200:
                errors.append("Crime year must be between 1900 and 2200.")
        except ValueError:
            errors.append("Enter a valid crime date and time.")

    if not 1 <= len(suspects) <= MAX_SUSPECTS:
        errors.append(f"Enter between 1 and {MAX_SUSPECTS} suspects.")

    for index, suspect in enumerate(suspects, start=1):
        _validate_text(
            suspect["name"],
            f"Suspect {index} name",
            120,
            errors,
            required=True,
        )
        if suspect["motive"] not in FACTOR_OPTIONS:
            errors.append(f"Choose a valid motive status for suspect {index}.")
        if suspect["means"] not in FACTOR_OPTIONS:
            errors.append(f"Choose a valid weapon-access status for suspect {index}.")
        if suspect["opportunity"] not in FACTOR_OPTIONS:
            errors.append(f"Choose a valid scene-presence status for suspect {index}.")
        if suspect["alibi"] not in ALIBI_OPTIONS:
            errors.append(f"Choose a valid alibi status for suspect {index}.")
        for factor, raw_value in suspect["fuzzy"].items():
            if not raw_value:
                continue
            try:
                score = float(raw_value)
            except ValueError:
                errors.append(
                    f"Enter a number from 0 to 10 for suspect {index} {factor.replace('_', ' ')}."
                )
                continue
            if not math.isfinite(score) or not 0 <= score <= 10:
                errors.append(
                    f"Keep suspect {index} {factor.replace('_', ' ')} between 0 and 10."
                )

    return errors


def _csrf_token():
    token = session.get("csrf_token")
    if token is None:
        token = secrets.token_urlsafe(32)
        session["csrf_token"] = token
    return token


def _require_valid_csrf():
    expected = session.get("csrf_token", "")
    provided = request.form.get("csrf_token", "")
    if not expected or not provided or not hmac.compare_digest(expected, provided):
        abort(400, description="The form session expired. Reload the page and try again.")


def _prolog_payload(crime, suspects):
    parsed_datetime = datetime.fromisoformat(crime["date_time"])
    return {
        "case": {
            "type": crime["crime_type"],
            "location": crime["location"],
            "date_time": {
                "year": parsed_datetime.year,
                "month": parsed_datetime.month,
                "day": parsed_datetime.day,
                "hour": parsed_datetime.hour,
                "minute": parsed_datetime.minute,
            },
            "weapon": crime["weapon"],
        },
        "suspects": [
            {
                "name": suspect["name"],
                "motive": suspect["motive"],
                "means": suspect["means"],
                "opportunity": suspect["opportunity"],
                "alibi": suspect["alibi"],
                "fuzzy": {
                    factor: _fuzzy_payload_value(suspect["fuzzy"][factor])
                    for factor in FUZZY_INPUTS
                },
            }
            for suspect in suspects
        ],
    }


def _fuzzy_payload_value(raw_value):
    if not raw_value:
        return "unknown"
    value = float(raw_value)
    return int(value) if value.is_integer() else value


def _call_prolog(goal, payload=None):
    """Run one of the fixed adapter goals and decode its JSON response."""
    command = [
        str(PROLOG_EXECUTABLE),
        "-q",
        "-s",
        str(PROLOG_ADAPTER),
        "-g",
        goal,
        "-t",
        "halt",
    ]
    try:
        completed = subprocess.run(
            command,
            input="" if payload is None else json.dumps(payload, ensure_ascii=True),
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=PROLOG_TIMEOUT_SECONDS,
            cwd=PROJECT_ROOT,
            check=False,
            shell=False,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise PrologExecutionError("SWI-Prolog could not complete the analysis.") from error

    if completed.returncode != 0:
        app.logger.error("SWI-Prolog adapter exited with code %s.", completed.returncode)
        raise PrologExecutionError("SWI-Prolog could not complete the analysis.")

    try:
        response = json.loads(completed.stdout)
    except json.JSONDecodeError as error:
        app.logger.error("SWI-Prolog adapter returned invalid JSON.")
        raise PrologExecutionError("SWI-Prolog returned an invalid response.") from error
    if not isinstance(response, dict):
        app.logger.error("SWI-Prolog adapter returned a non-object response.")
        raise PrologExecutionError("SWI-Prolog returned an invalid response.")
    return response


def _validate_results(results, expected_names=None):
    if not isinstance(results, list) or not 1 <= len(results) <= MAX_SUSPECTS:
        raise PrologExecutionError("SWI-Prolog returned an incomplete response.")
    if expected_names is not None and len(results) != len(expected_names):
        raise PrologExecutionError("SWI-Prolog returned an incomplete response.")

    for index, result in enumerate(results):
        if not isinstance(result, dict):
            raise PrologExecutionError("SWI-Prolog returned an invalid suspect result.")
        if expected_names is not None and result.get("name") != expected_names[index]:
            raise PrologExecutionError("SWI-Prolog returned an unexpected suspect.")
        if (
            not isinstance(result.get("name"), str)
            or result.get("assessment") not in ASSESSMENT_LABELS
            or not isinstance(result.get("rule_matches"), bool)
            or result.get("rule_matches")
            != (result.get("assessment") == "matches_rule")
            or result.get("motive") not in FACTOR_OPTIONS
            or result.get("means") not in FACTOR_OPTIONS
            or result.get("opportunity") not in FACTOR_OPTIONS
            or result.get("alibi")
            not in ("verified", "unverified", "not_provided", "contradicted", "unknown")
            or not isinstance(result.get("explanation"), str)
        ):
            raise PrologExecutionError("SWI-Prolog returned an invalid suspect result.")
        if any(
            not isinstance(result.get(key), list)
            or not all(isinstance(item, str) for item in result[key])
            for key in (
                "satisfied_conditions",
                "missing_conditions",
                "not_satisfied_conditions",
            )
        ):
            raise PrologExecutionError("SWI-Prolog returned invalid rule conditions.")
        fuzzy = result.get("fuzzy")
        if (
            not isinstance(fuzzy, dict)
            or fuzzy.get("status")
            not in ("scored", "insufficient_information")
            or not isinstance(fuzzy.get("label"), str)
            or not isinstance(fuzzy.get("missing_inputs"), list)
            or not all(isinstance(item, str) for item in fuzzy["missing_inputs"])
            or not isinstance(fuzzy.get("rules_fired"), list)
        ):
            raise PrologExecutionError("SWI-Prolog returned an invalid fuzzy result.")
        if fuzzy["status"] == "scored":
            score = fuzzy.get("score")
            if (
                not isinstance(score, (int, float))
                or not math.isfinite(score)
                or not 0 <= score <= 100
                or fuzzy.get("label") not in ("Low", "Medium", "High")
                or fuzzy["missing_inputs"]
                or not fuzzy["rules_fired"]
                or any(
                    not isinstance(rule, dict)
                    or not isinstance(rule.get("name"), str)
                    or not isinstance(rule.get("activation"), (int, float))
                    or not 0 < rule["activation"] <= 1
                    for rule in fuzzy["rules_fired"]
                )
            ):
                raise PrologExecutionError("SWI-Prolog returned an invalid fuzzy score.")
        elif (
            fuzzy.get("label") != "Unknown"
            or "score" in fuzzy
            or not fuzzy["missing_inputs"]
            or fuzzy["rules_fired"]
        ):
            raise PrologExecutionError("SWI-Prolog returned an invalid unknown fuzzy result.")


def _run_prolog(crime, suspects):
    """Send validated JSON data without interpolating it into Prolog source."""
    response = _call_prolog("web_main", _prolog_payload(crime, suspects))
    results = response.get("results")
    expected_names = [suspect["name"] for suspect in suspects]
    _validate_results(results, expected_names)
    return results


def _run_fixture():
    """Return read-only example results computed from the bundled Prolog facts."""
    response = _call_prolog("fixture_main")
    case = response.get("case")
    results = response.get("results")
    _validate_results(results)
    if (
        not isinstance(case, dict)
        or case.get("crime_type") not in CRIME_TYPES
        or not isinstance(case.get("case_id"), str)
        or not isinstance(case.get("location"), str)
        or not isinstance(case.get("victim"), str)
        or not isinstance(case.get("weapon"), str)
        or not isinstance(case.get("time_zone"), str)
        or not isinstance(case.get("date_time"), dict)
    ):
        raise PrologExecutionError("SWI-Prolog returned invalid bundled case data.")
    return {"case": case, "results": results}


@app.context_processor
def inject_template_values():
    return {
        "csrf_token": _csrf_token,
        "crime_types": CRIME_TYPES,
        "factor_options": FACTOR_OPTIONS,
        "alibi_options": ALIBI_OPTIONS,
        "status_labels": STATUS_LABELS,
        "assessment_labels": ASSESSMENT_LABELS,
    }


def _render_homepage(crime, suspects, errors, status=200):
    try:
        fixture = _run_fixture()
        fixture_error = None
    except PrologExecutionError:
        app.logger.exception("The bundled Prolog case could not be loaded.")
        fixture = None
        fixture_error = "The bundled Prolog case is currently unavailable; no example results are shown."
    return render_template(
        "index.html",
        crime=crime,
        suspects=suspects,
        errors=errors,
        fixture=fixture,
        fixture_error=fixture_error,
    ), status


@app.get("/")
def homepage():
    return _render_homepage(
        crime={
            "crime_type": "",
            "location": "",
            "date": "",
            "time": "",
            "date_time": "",
            "weapon": "",
        },
        suspects=[_blank_suspect()],
        errors=[],
    )


@app.get("/style.css")
def stylesheet():
    return send_from_directory(FRONTEND_DIR, "style.css")


@app.get("/assets/<path:filename>")
def frontend_asset(filename):
    return send_from_directory(ASSETS_DIR, filename)


@app.get("/health")
def health():
    return jsonify(
        {
            "application_name": "Infera AI",
            "status": "healthy",
            "prolog_executable_available": PROLOG_EXECUTABLE.is_file(),
        }
    )


@app.post("/suspects/edit")
def edit_suspects():
    _require_valid_csrf()
    row_count = _read_row_count(request.form)
    if row_count is None:
        crime, suspects = _read_form_state(request.form)
        errors = [f"Use between 1 and {MAX_SUSPECTS} suspect rows."]
        return _render_homepage(crime, suspects, errors, status=400)

    crime, suspects = _read_form_state(request.form, row_count)
    action = "remove" if "remove_index" in request.form else request.form.get("action")
    errors = []
    if action == "add":
        if row_count >= MAX_SUSPECTS:
            errors.append(f"A maximum of {MAX_SUSPECTS} suspects is allowed.")
        else:
            suspects.append(_blank_suspect())
    elif action == "remove":
        try:
            remove_index = int(request.form.get("remove_index", ""))
        except ValueError:
            remove_index = -1
        if not 0 <= remove_index < len(suspects):
            errors.append("Select a valid suspect row to remove.")
        elif len(suspects) == 1:
            errors.append("At least one suspect is required.")
        else:
            suspects.pop(remove_index)
    else:
        errors.append("Choose whether to add or remove a suspect.")

    return _render_homepage(crime, suspects, errors, status=400 if errors else 200)


@app.post("/analyze")
def analyze():
    _require_valid_csrf()
    row_count = _read_row_count(request.form)
    if row_count is None:
        crime, suspects = _read_form_state(request.form)
        errors = [f"Enter between 1 and {MAX_SUSPECTS} suspects."]
        return _render_homepage(crime, suspects, errors, status=400)

    crime, suspects = _read_form_state(request.form, row_count)
    errors = _validate_submission(crime, suspects)
    if errors:
        return _render_homepage(crime, suspects, errors, status=400)

    try:
        results = _run_prolog(crime, suspects)
    except PrologExecutionError:
        app.logger.exception("Investigation analysis failed.")
        return render_template("error.html"), 502

    return render_template("results.html", crime=crime, results=results)


if __name__ == "__main__":
    # This development server listens only on this computer.
    app.run(host="127.0.0.1", port=5000, debug=True)
