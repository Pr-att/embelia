# /// script
# requires-python = ">=3.11"
# dependencies = ["pandas", "scikit-learn"]
# ///
"""Trains Embelia's heart model. Run from the repo root: uv run ml/train.py

The app asks about five habits. The full heart score (Life's Essential 8) also
needs blood pressure, cholesterol and blood sugar. This model estimates the
points for those three from age, sex, BMI and what a doctor has already told the
person.

Data: NHANES 2017 to March 2020, a public CDC survey that examined and tested
real people in the US. It is downloaded on every run and never stored here.
Height and weight are the self-reported ones, because that is what the app gets.

Writes lib/features/health/heart_model.dart, and test cases so the Dart code can be
checked against this file.
"""
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import pandas as pd
from sklearn.ensemble import HistGradientBoostingRegressor
from sklearn.linear_model import LinearRegression
from sklearn.model_selection import GroupKFold

URL = "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles/P_{}.xpt"
PARTS = ["pressure", "cholesterol", "sugar"]
INPUTS = ["age", "male", "bmi", "told_pressure", "told_cholesterol", "diabetes", "prediabetes"]


def load():
    names = ["DEMO", "WHQ", "BPXO", "TCHOL", "HDL", "GHB", "DIQ", "BPQ"]
    read = lambda n: pd.read_sas(URL.format(n), format="xport", encoding="infer").set_index("SEQN")
    with ThreadPoolExecutor() as pool:
        d = pd.concat(pool.map(read, names), axis=1)
    d = d[d.RIDAGEYR.between(20, 79) & (d.RIDEXPRG != 1) & (d.WTMECPRP > 0)]

    # Values from 7777 up mean "refused" or "don't know".
    metres = d.WHD010.where(d.WHD010 < 100) * 0.0254
    kilos = d.WHD020.where(d.WHD020 < 1000) * 0.45359
    systolic = d[["BPXOSY1", "BPXOSY2", "BPXOSY3"]].mean(axis=1)
    diastolic = d[["BPXODI1", "BPXODI2", "BPXODI3"]].mean(axis=1)
    non_hdl = d.LBXTC - d.LBDHDD
    a1c = d.LBXGH
    diabetes = (d.DIQ010 == 1) | (a1c >= 6.5)

    # The published Life's Essential 8 points. The same bands are in
    # lib/features/health/heart_score.dart.
    pressure = np.select(
        [(systolic >= 160) | (diastolic >= 100), (systolic >= 140) | (diastolic >= 90),
         (systolic >= 130) | (diastolic >= 80), systolic >= 120], [0, 25, 50, 75], 100)
    cholesterol = np.select([non_hdl >= 220, non_hdl >= 190, non_hdl >= 160, non_hdl >= 130],
                            [0, 20, 40, 60], 100)
    sugar = np.select([diabetes & (a1c >= 10), diabetes & (a1c >= 9), diabetes & (a1c >= 8),
                       diabetes & (a1c >= 7), diabetes, a1c >= 5.7], [0, 10, 20, 30, 40, 60], 100)
    treated = lambda points, on: np.where(on & (points > 0), points - 20, points)

    people = pd.DataFrame({
        "age": d.RIDAGEYR, "male": (d.RIAGENDR == 1) * 1.0, "bmi": kilos / metres**2,
        "pressure": treated(pressure, d.BPQ050A == 1),
        "cholesterol": treated(cholesterol, d.BPQ100D == 1),
        "sugar": sugar, "weight": d.WTMECPRP,
        # "Has a doctor told you...?" No answer counts as no.
        "told_pressure": (d.BPQ020 == 1) * 1.0, "told_cholesterol": (d.BPQ080 == 1) * 1.0,
        "diabetes": (d.DIQ010 == 1) * 1.0,
        "prediabetes": ((d.DIQ010 != 1) & ((d.DIQ010 == 3) | (d.DIQ160 == 1))) * 1.0,
        # People sampled together stay on the same side of every split.
        "group": d.SDMVSTRA * 10 + d.SDMVPSU,
    })
    return people[systolic.notna() & diastolic.notna() & non_hdl.notna() & a1c.notna()].dropna()


def features(p):
    a = p.age - 50
    b = p.bmi.clip(18.5, 50) - 30
    return np.column_stack([a, a**2, p.male, a * p.male, b, b**2, p[INPUTS[3:]]])


def held_out(people, x, make):
    """Predictions for each person from models that never saw them."""
    out = np.zeros((len(people), 3))
    for train, test in GroupKFold(10).split(x, groups=people.group):
        for j, part in enumerate(PARTS):
            model = make().fit(x[train], people[part].iloc[train],
                               sample_weight=people.weight.iloc[train])
            out[test, j] = model.predict(x[test]).clip(0, 100)
    return out


def main():
    people = load()
    x = features(people)
    truth, w = people[PARTS].to_numpy(), people.weight.to_numpy()
    # Error in points of the full score: these are three of its eight parts.
    miss = lambda guess: np.abs((guess - truth).sum(axis=1)) / 8
    mean_error = lambda guess: np.average(miss(guess), weights=w)

    guess = held_out(people, x, LinearRegression)
    errors = {
        "average person": mean_error(held_out(people, x * 0, LinearRegression)),
        "no doctor question": mean_error(held_out(people, x[:, :6], LinearRegression)),
        "this model": mean_error(guess),
        "boosted trees": mean_error(held_out(
            people, x, lambda: HistGradientBoostingRegressor(max_depth=3, max_iter=80))),
    }
    total, hidden = guess.sum(axis=1), truth.sum(axis=1)
    centre = np.average(hidden, weights=w)
    r2 = 1 - np.average((total - hidden)**2, weights=w) / np.average((hidden - centre)**2, weights=w)

    # How far off 9 in 10 people are at most, for every mix of real readings.
    # Bit j of the index is set when part j was measured.
    ranges = []
    for known in range(8):
        measured = np.array([known >> j & 1 for j in range(3)], bool)
        m = miss(np.where(measured, truth, guess))
        order = np.argsort(m)
        share = np.cumsum(w[order]) / w.sum()
        ranges.append(int(np.ceil(m[order][np.searchsorted(share, 0.9)])))

    print(f"{len(people)} people. Average error in full-score points, on people held out:")
    for name, error in errors.items():
        print(f"  {name:18} {error:.2f}")
    print(f"Explains {r2:.0%} of the differences in the three tests. 90% ranges: {ranges}")

    models = [LinearRegression().fit(x, people[p], sample_weight=w) for p in PARTS]
    rows = "\n".join(
        f"  // {p}\n  [{', '.join(f'{c:.6f}' for c in [m.intercept_, *m.coef_])}],"
        for p, m in zip(PARTS, models))
    with open("lib/features/health/heart_model.dart", "w") as f:
        f.write(f"""// Written by ml/train.py. Do not edit: change that file and run it again.
//
// Trained on {len(people)} US adults aged 20 to 79 (NHANES 2017 to March 2020).
// Average error in full-score points on people it had not seen: {errors['this model']:.1f}.
// Guessing the average person for everyone: {errors['average person']:.1f}.

/// Per test: intercept, a, a², male, a × male, b, b², then 1 or 0 for told by a
/// doctor: high blood pressure, high cholesterol, diabetes, prediabetes.
/// Here a = age - 50 and b = BMI (held to 18.5–50) - 30.
const heartModel = [
{rows}
];

/// How many points off 9 in 10 people are at most. Bit 0 of the index is set
/// when blood pressure was measured, bit 1 cholesterol, bit 2 blood sugar.
const heartRange = {ranges};
""")

    cases = pd.DataFrame([
        (20, 1, 17, 0, 0, 0, 0), (25, 0, 22, 0, 0, 0, 1), (40, 1, 27.5, 1, 0, 0, 0),
        (50, 0, 30, 0, 1, 0, 0), (79, 1, 24, 1, 1, 1, 0), (65, 0, 55, 0, 0, 0, 0),
    ], columns=INPUTS)
    answers = np.column_stack([m.predict(features(cases)).clip(0, 100) for m in models])
    lines = []
    for case, points in zip(cases.itertuples(index=False), answers):
        told = [bool(v) for v in case[3:]]
        lines.append(f"  (age: {case.age}, male: {bool(case.male)}, bmi: {case.bmi}, told: {told}, "
                     .replace("True", "true").replace("False", "false")
                     + f"points: [{', '.join(f'{p:.3f}' for p in points)}]),")
    with open("test/heart_model_cases.dart", "w") as f:
        f.write("// Written by ml/train.py: what the Python model says for these people.\n"
                "const heartModelCases = [\n" + "\n".join(lines) + "\n];\n")


if __name__ == "__main__":
    main()
