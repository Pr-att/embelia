class HealthProfile {
  int? age;
  int? height;
  double? weight;
  double? avgHoursOfSleep;
  double? avgActivityHours;
  String? gender;
  List<String>? medicalConditions;
  List<String>? allergies;
  String? diet;
  List<String>? exerciseRoutine;
  String? smokingHabits;
  String? alcoholConsumption;
  String? recreationalDrugUse;
  String? stressManagement;
  List<String>? mentalHealthHistory;
  List<String>? familyHistory;
  String? sleepSchedule;
  String? screenTime;
  String? occupation;
  String? occupationalExposures;
  String? travelHistory;
  String? menstrualHistory;
  String? additionalNotes;

  HealthProfile(
      {this.age,
      this.height,
      this.weight,
      this.avgHoursOfSleep,
      this.avgActivityHours,
      this.gender,
      this.medicalConditions,
      this.allergies,
      this.diet,
      this.exerciseRoutine,
      this.smokingHabits,
      this.alcoholConsumption,
      this.recreationalDrugUse,
      this.stressManagement,
      this.mentalHealthHistory,
      this.familyHistory,
      this.sleepSchedule,
      this.screenTime,
      this.occupation,
      this.occupationalExposures,
      this.travelHistory,
      this.menstrualHistory,
      this.additionalNotes});

  HealthProfile.fromJson(Map<String, dynamic> json) {
    age = json['age'];
    height = json['height'];
    weight = json['weight'];
    avgHoursOfSleep = json['avgHoursOfSleep'];
    avgActivityHours = json['avgActivityHours'];
    gender = json['gender'];
    medicalConditions = json['medicalConditions'].cast<String>();
    allergies = json['allergies'].cast<String>();
    diet = json['diet'];
    exerciseRoutine = json['exerciseRoutine'].cast<String>();
    smokingHabits = json['smokingHabits'];
    alcoholConsumption = json['alcoholConsumption'];
    recreationalDrugUse = json['recreationalDrugUse'];
    stressManagement = json['stressManagement'];
    mentalHealthHistory = json['mentalHealthHistory'].cast<String>();
    familyHistory = json['familyHistory'].cast<String>();
    sleepSchedule = json['sleepSchedule'];
    screenTime = json['screenTime'];
    occupation = json['occupation'];
    occupationalExposures = json['occupationalExposures'];
    travelHistory = json['travelHistory'];
    menstrualHistory = json['menstrualHistory'];
    additionalNotes = json['additionalNotes'];
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['age'] = age;
    data['height'] = height;
    data['weight'] = weight;
    data['avgHoursOfSleep'] = avgHoursOfSleep;
    data['avgActivityHours'] = avgActivityHours;
    data['gender'] = gender;
    data['medicalConditions'] = medicalConditions;
    data['allergies'] = allergies;
    data['diet'] = diet;
    data['exerciseRoutine'] = exerciseRoutine;
    data['smokingHabits'] = smokingHabits;
    data['alcoholConsumption'] = alcoholConsumption;
    data['recreationalDrugUse'] = recreationalDrugUse;
    data['stressManagement'] = stressManagement;
    data['mentalHealthHistory'] = mentalHealthHistory;
    data['familyHistory'] = familyHistory;
    data['sleepSchedule'] = sleepSchedule;
    data['screenTime'] = screenTime;
    data['occupation'] = occupation;
    data['occupationalExposures'] = occupationalExposures;
    data['travelHistory'] = travelHistory;
    data['menstrualHistory'] = menstrualHistory;
    data['additionalNotes'] = additionalNotes;
    return data;
  }
}
