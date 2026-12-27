// Written by ml/train.py. Do not edit: change that file and run it again.
//
// Trained on 6439 US adults aged 20 to 79 (NHANES 2017 to March 2020).
// Average error in full-score points on people it had not seen: 4.5.
// Guessing the average person for everyone: 6.3.

/// Per test: intercept, a, a², male, a × male, b, b², then 1 or 0 for told by a
/// doctor: high blood pressure, high cholesterol, diabetes, prediabetes.
/// Here a = age - 50 and b = BMI (held to 18.5–50) - 30.
const heartModel = [
  // pressure
  [
    74.599996,
    -0.685358,
    0.002193,
    -4.238006,
    0.284276,
    -0.440990,
    0.020326,
    -25.697949,
    3.671834,
    -1.880022,
    -0.633044
  ],
  // cholesterol
  [
    66.242122,
    -0.362096,
    0.015185,
    -1.463604,
    0.390346,
    -0.729456,
    0.052264,
    3.317954,
    -17.321496,
    5.966677,
    -1.125957
  ],
  // sugar
  [
    88.436649,
    -0.297850,
    0.002231,
    -1.173187,
    0.005692,
    -0.451147,
    0.001125,
    -0.348072,
    1.067030,
    -54.237743,
    -14.278508
  ],
];

/// How many points off 9 in 10 people are at most. Bit 0 of the index is set
/// when blood pressure was measured, bit 1 cholesterol, bit 2 blood sugar.
const heartRange = [10, 7, 7, 4, 9, 6, 6, 0];
