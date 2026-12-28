import re
import unittest

from app import _run_fixture, app


class InvestigationWebTests(unittest.TestCase):
    def setUp(self):
        app.config.update(TESTING=True)
        self.client = app.test_client()
        homepage = self.client.get("/")
        self.assertEqual(homepage.status_code, 200)
        match = re.search(rb'name="csrf_token" value="([^"]+)"', homepage.data)
        self.assertIsNotNone(match)
        self.csrf_token = match.group(1).decode("ascii")

    @staticmethod
    def suspect(
        name="Test Suspect",
        motive="yes",
        means="yes",
        opportunity="yes",
        alibi="not_provided",
        fuzzy=None,
    ):
        return {
            "name": name,
            "motive": motive,
            "means": means,
            "opportunity": opportunity,
            "alibi": alibi,
            "fuzzy": fuzzy or {},
        }

    def form(self, suspects, **crime_overrides):
        crime = {
            "crime_type": "burglary",
            "location": "Model Town, Lahore",
            "date_time": "2025-05-10T21:30",
            "weapon": "crowbar",
        }
        crime.update(crime_overrides)
        data = {
            **crime,
            "csrf_token": self.csrf_token,
            "suspect_count": str(len(suspects)),
        }
        for index, suspect in enumerate(suspects):
            for key, value in suspect.items():
                if key == "fuzzy":
                    for factor, score in value.items():
                        data[f"fuzzy_{factor}[{index}]"] = score
                else:
                    data[f"{key if key != 'name' else 'suspect_name'}[{index}]"] = value
        return data

    def analyze(self, suspects, **crime_overrides):
        return self.client.post(
            "/analyze", data=self.form(suspects, **crime_overrides)
        )

    def test_homepage_assets_and_health_endpoint(self):
        stylesheet = self.client.get("/style.css")
        logo = self.client.get("/assets/infera-logo.png")
        health = self.client.get("/health")

        self.assertEqual(stylesheet.status_code, 200)
        self.assertIn(b".top-nav", stylesheet.data)
        self.assertEqual(logo.status_code, 200)
        self.assertTrue(logo.mimetype.startswith("image/"))
        self.assertEqual(health.status_code, 200)
        self.assertEqual(health.json["application_name"], "Infera AI")
        self.assertTrue(health.json["prolog_executable_available"])
        stylesheet.close()
        logo.close()

    def test_all_conditions_without_verified_alibi_matches_rule(self):
        response = self.analyze([self.suspect(name="Ayesha Malik")])

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Matches the investigation rule", page)
        self.assertIn("does not prove where the person was", page)
        self.assertIn("not a finding of guilt", page)

    def test_verified_alibi_prevents_rule_match(self):
        response = self.analyze([self.suspect(alibi="verified")])

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Does not match the investigation rule", page)
        self.assertIn("Confirmed whereabouts recorded", page)

    def test_unverified_alibi_is_not_treated_as_verified_or_false(self):
        response = self.analyze([self.suspect(alibi="unverified")])

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Matches the investigation rule", page)
        self.assertIn("does not prove where the person was", page)

    def test_unknown_factors_are_reported_as_insufficient(self):
        response = self.analyze(
            [
                self.suspect(
                    motive="unknown",
                    means="unknown",
                    opportunity="unknown",
                    alibi="unverified",
                )
            ]
        )

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Not enough information", page)
        self.assertIn("Possible reason - unknown", page)

    def test_multiple_suspects_receive_independent_results(self):
        response = self.analyze(
            [
                self.suspect(name="Candidate One"),
                self.suspect(name="Candidate Two", motive="no"),
            ]
        )

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Candidate One", page)
        self.assertIn("Candidate Two", page)
        self.assertIn("Matches the investigation rule", page)
        self.assertIn("Does not match the investigation rule", page)

    def test_means_is_unknown_if_no_relevant_weapon_was_supplied(self):
        response = self.analyze([self.suspect()], weapon="")

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("treated as unknown", page)
        self.assertIn(">Unknown</strong>", page)
        self.assertIn("Not enough information", page)

    def test_fuzzy_score_and_fired_rules_are_returned_by_prolog(self):
        response = self.analyze(
            [
                self.suspect(
                    name="Fuzzy High Candidate",
                    fuzzy={
                        "motive_strength": "9",
                        "access_strength": "9",
                        "presence_strength": "9",
                        "whereabouts_strength": "1",
                    },
                )
            ]
        )

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Fuzzy suspicion score", page)
        self.assertIn("High", page)
        self.assertIn("Strong reason, item access, and location evidence", page)
        self.assertIn("Activation 1.00", page)

    def test_unknown_fuzzy_ratings_are_not_treated_as_zero(self):
        response = self.analyze([self.suspect()])

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Not scored", page)
        self.assertIn("Unknown ratings are not treated as zero", page)
        self.assertIn("Possible reason strength", page)
        self.assertNotIn("0.0 / 100", page)

    def test_fuzzy_score_does_not_replace_existing_rule_assessment(self):
        response = self.analyze(
            [
                self.suspect(
                    alibi="verified",
                    fuzzy={
                        "motive_strength": "10",
                        "access_strength": "10",
                        "presence_strength": "10",
                        "whereabouts_strength": "0",
                    },
                )
            ]
        )

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("Does not match the investigation rule", page)
        self.assertIn("/ 100", page)
        self.assertIn("High", page)
        self.assertIn("fuzzy suspicion score", page.lower())

    def test_out_of_range_fuzzy_rating_is_rejected(self):
        response = self.client.post(
            "/analyze",
            data=self.form(
                [
                    self.suspect(
                        fuzzy={
                            "motive_strength": "10.1",
                        }
                    )
                ]
            ),
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn("between 0 and 10", response.get_data(as_text=True))

    def test_invalid_submission_is_rejected(self):
        invalid = self.form([self.suspect()], location="")
        invalid["motive[0]"] = "not-a-supported-status"
        response = self.client.post("/analyze", data=invalid)

        self.assertEqual(response.status_code, 400)
        page = response.get_data(as_text=True)
        self.assertIn("Crime location is required", page)
        self.assertIn("valid motive status", page)

    def test_separate_crime_date_and_time_are_combined_for_prolog(self):
        data = self.form([self.suspect(name="Split Date Candidate")])
        data.pop("date_time")
        data["crime_date"] = "2025-05-10"
        data["crime_time"] = "21:30"

        response = self.client.post("/analyze", data=data)

        self.assertEqual(response.status_code, 200)
        page = response.get_data(as_text=True)
        self.assertIn("2025-05-10 21:30", page)
        self.assertIn("Split Date Candidate", page)

    def test_missing_split_crime_time_is_reported_and_date_is_preserved(self):
        data = self.form([self.suspect()])
        data.pop("date_time")
        data["crime_date"] = "2025-05-10"
        data["crime_time"] = ""

        response = self.client.post("/analyze", data=data)

        self.assertEqual(response.status_code, 400)
        self.assertIn("Crime time is required", response.get_data(as_text=True))
        self.assertIn(b'value="2025-05-10"', response.data)

    def test_each_submission_is_isolated_from_previous_requests(self):
        matching = [self.suspect(name="Isolated Candidate")]
        non_matching = [
            self.suspect(
                name="Separate Candidate",
                motive="unknown",
                means="unknown",
                opportunity="unknown",
            )
        ]

        first = self.analyze(matching)
        second = self.analyze(non_matching)
        third = self.analyze(matching)

        self.assertIn("Matches the investigation rule", first.get_data(as_text=True))
        self.assertIn("Not enough information", second.get_data(as_text=True))
        self.assertIn("Matches the investigation rule", third.get_data(as_text=True))
        self.assertNotIn("Isolated Candidate", second.get_data(as_text=True))

    def test_suspects_can_be_added_and_removed_without_javascript(self):
        first = self.suspect(name="First")
        add_form = self.form([first])
        add_form["action"] = "add"
        added = self.client.post("/suspects/edit", data=add_form)

        self.assertEqual(added.status_code, 200)
        self.assertIn(b'name="suspect_name[1]"', added.data)
        self.assertIn(b'value="First"', added.data)

        remove_form = self.form([first, self.suspect(name="Second")])
        remove_form["remove_index"] = "0"
        removed = self.client.post("/suspects/edit", data=remove_form)

        self.assertEqual(removed.status_code, 200)
        self.assertIn(b'name="suspect_name[0]"', removed.data)
        self.assertIn(b'value="Second"', removed.data)
        self.assertNotIn(b'value="First"', removed.data)

    def test_missing_csrf_token_is_rejected(self):
        response = self.client.post("/analyze", data={"suspect_count": "1"})

        self.assertEqual(response.status_code, 400)

    def test_read_only_case_file_uses_existing_prolog_facts_and_results(self):
        response = self.client.get("/")
        page = response.get_data(as_text=True)

        self.assertEqual(response.status_code, 200)
        self.assertIn('href="#cases"', page)
        self.assertIn("case_2025_031", page)
        for name in (
            "Hamza Siddiqui",
            "Ayesha Malik",
            "Bilal Ahmed",
            "Zainab Shah",
            "Usman Ali",
        ):
            self.assertIn(name, page)
        self.assertIn("Matches the investigation rule", page)
        self.assertIn("Not enough information", page)
        self.assertIn("Computed by SWI-Prolog", page)

    def test_bundled_case_assessments_reflect_fixture_facts(self):
        fixture = _run_fixture()
        results = {result["name"]: result for result in fixture["results"]}

        self.assertEqual(fixture["case"]["victim"], "Sana Iqbal")
        self.assertEqual(
            set(results),
            {
                "Hamza Siddiqui",
                "Ayesha Malik",
                "Bilal Ahmed",
                "Zainab Shah",
                "Usman Ali",
            },
        )
        self.assertEqual(results["Hamza Siddiqui"]["assessment"], "matches_rule")
        self.assertEqual(results["Hamza Siddiqui"]["fuzzy"]["label"], "High")
        self.assertEqual(results["Ayesha Malik"]["alibi"], "verified")
        self.assertEqual(results["Ayesha Malik"]["assessment"], "does_not_match")
        self.assertEqual(results["Ayesha Malik"]["fuzzy"]["label"], "Low")
        self.assertEqual(results["Bilal Ahmed"]["motive"], "unknown")
        self.assertEqual(
            results["Bilal Ahmed"]["assessment"], "insufficient_information"
        )
        self.assertEqual(
            results["Bilal Ahmed"]["fuzzy"]["status"], "insufficient_information"
        )
        self.assertEqual(results["Zainab Shah"]["means"], "no")
        self.assertEqual(results["Usman Ali"]["opportunity"], "no")


if __name__ == "__main__":
    unittest.main()
