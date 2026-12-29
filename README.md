# Infera AI

A university project that uses logical rules to check suspects in a fictional crime case. It does not predict or prove guilt.

## Features
- Enter crime details and up to 10 suspects
- Checks motive, weapon access, scene presence and alibi
- Explains the reason for each result
- Includes a sample burglary case
- Treats unknown information separately from "no"

## Technologies
- SWI-Prolog (facts and rules)
- Python and Flask (web server)
- HTML and CSS (frontend)

## Project Structure
- `backend/` - Flask app
- `frontend/` - HTML, CSS and images
- `prolog/` - facts, rules and explanations

## How to Run
1. Install Python and SWI-Prolog.
2. Install the requirements: `pip install -r backend/requirements.txt`
3. Start the app: `python backend/app.py`
4. Open http://127.0.0.1:5000

## Disclaimer
All people and events are fictional. Results are not legal findings.
