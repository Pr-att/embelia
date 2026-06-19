import 'dart:convert';

import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:embelia/constants.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:embelia/utils/health_score.dart';
import 'package:lottie/lottie.dart';

import '../authentication/user_auth.dart';
import '../routes/router.dart';

class UserHealthProfile extends StatefulWidget {
  const UserHealthProfile({super.key});

  @override
  State<UserHealthProfile> createState() => _UserHealthProfileState();
}

class _UserHealthProfileState extends State<UserHealthProfile>
    with SingleTickerProviderStateMixin {
  final PageController _controller = PageController(initialPage: 0);
  late AnimationController _lottieController;
  bool _isAnimating = true;

  @override
  void initState() {
    _isAnimating = true;
    _lottieController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    Future.delayed(const Duration(seconds: 10), () {
      if (!mounted) return;
      _lottieController.stop();
    });
    super.initState();
  }

  @override
  void dispose() {
    _controller.dispose();
    _lottieController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text(
          "Hello There!",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontFamily: 'Ubuntu',
          ),
        ),
        backgroundColor: MyColor.primaryColor,
        centerTitle: true,
      ),
      body: Center(
        child: Column(
          children: [
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  const SizedBox(
                    width: 20,
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        flex: 3,
                        child: Text(
                          "Embelia",
                          style: TextStyle(
                            fontSize: 45,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Raleway',
                            color: Color(MyColorHexCode.cerise),
                          ),
                        ),
                      ),
                      if (_isAnimating == true)
                        Expanded(
                          flex: 3,
                          child: AnimatedTextKit(
                            totalRepeatCount: 1,
                            animatedTexts: [
                              RotateAnimatedText(
                                'HAPPY',
                                textStyle: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Raleway',
                                  color: Colors.black,
                                ),
                              ),
                              RotateAnimatedText(
                                'HEALTHY',
                                textStyle: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Raleway',
                                  color: Colors.black,
                                ),
                              ),
                              RotateAnimatedText(
                                'HOLISTIC',
                                textStyle: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Raleway',
                                  color: Colors.black,
                                ),
                              ),
                            ],
                            onFinished: () {
                              setState(() {
                                _isAnimating = false;
                              });
                            },
                          ),
                        )
                      else
                        Expanded(
                          flex: 3,
                          child: SizedBox(
                            width: MediaQuery.of(context).size.width * 0.6,
                            child: const Text(
                              "Your Personal Health Assistant",
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Raleway',
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    flex: 3,
                    child: Lottie.asset(
                      "assets/stickers/hello-bot.json",
                      frameBuilder: (context, child, composition) {
                        return AnimatedOpacity(
                          opacity: composition == null ? 0 : 1,
                          duration: const Duration(seconds: 1),
                          curve: Curves.easeOut,
                          child: child,
                        );
                      },
                      frameRate: FrameRate.max,
                      controller: _lottieController,
                      fit: BoxFit.fill,
                    ),
                  ),
                  const SizedBox(
                    width: 20,
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 15,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                transform: Matrix4.translationValues(5, 5, 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.all(20),
                child: PageView(
                  controller: _controller,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question: "How old are you?",
                      min: 18,
                      max: 80,
                      questionID: "Age",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question: "What is your height (in cm)?",
                      min: 140,
                      max: 200,
                      questionID: "Height",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question: "What is your weight (in kg)?",
                      min: 40,
                      max: 150,
                      questionID: "Weight",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question: "How many hours do you sleep per night?",
                      min: 4,
                      max: 12,
                      questionID: "Avg. Hours of Sleep",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question:
                          "How many hours do you engage in physical activity per day?",
                      min: 0,
                      max: 5,
                      questionID: "Physical Activity Hours",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "Select your gender",
                      options: const ["Male", "Female"],
                      questionID: "Gender",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "Do you have any medical conditions?",
                      options: const ["No", "Yes"],
                      questionID: "Medical Conditions",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "Do you have any allergies?",
                      options: const ["No", "Yes"],
                      questionID: "Allergies",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What is your dietary preference?",
                      options: const [
                        "Balanced",
                        "Vegetarian",
                        "Vegan",
                        "Non Vegetarian",
                        "Paleo",
                        "Keto"
                      ],
                      questionID: "Diet",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What best describes your exercise routine?",
                      options: const [
                        "Regular",
                        "Irregular",
                        "Sedentary",
                        "Athletic"
                      ],
                      questionID: "Exercise Routine",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What best describes your smoking habits?",
                      options: const [
                        "Non-Smoker",
                        "Smoker",
                        "Occasional",
                        "Former Smoker"
                      ],
                      questionID: "Smoking Habits",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What best describes your alcohol consumption?",
                      options: const ["Low", "Moderate", "High", "Non-Drinker"],
                      questionID: "Alcohol Consumption",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "Do you use recreational drugs?",
                      options: const ["No", "Yes", "Recreational"],
                      questionID: "Recreational Drug Use",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "How would you rate your stress management?",
                      options: const ["Poor", "Good", "Moderate", "Excellent"],
                      questionID: "Stress Management",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question:
                          "Do you have a history of mental health issues?",
                      options: const [
                        "Stable",
                        "History",
                        "Depression",
                        "Anxiety"
                      ],
                      questionID: "Mental Health History",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question:
                          "Is there a family history of genetic conditions?",
                      options: const ["No", "Yes", "Genetic Conditions"],
                      questionID: "Family History",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What best describes your sleep schedule?",
                      options: const [
                        "Regular",
                        "Irregular",
                        "Night Owl",
                        "Early Bird"
                      ],
                      questionID: "Sleep Schedule",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: false,
                      question:
                          "How many hours of screen time do you have daily?",
                      min: 1,
                      max: 10,
                      questionID: "Screen Time",
                      controller: _controller,
                    ),
                    HealthProfileCard(
                      isMultipleAnswer: true,
                      question: "What is your occupation?",
                      options: const [
                        "Office Job",
                        "Manual Labor",
                        "Student",
                        "Other",
                        "Healthcare Professional",
                        "Freelancer"
                      ],
                      questionID: "Occupation",
                      controller: _controller,
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            const Expanded(
              flex: 1,
              child: Text(
                "*All data is stored anonymously",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  fontFamily: 'Ubuntu',
                  color: Colors.black,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HealthProfileCard extends StatefulWidget {
  final bool isMultipleAnswer;
  final String question;
  final String questionID;
  final List<String>? options;
  final PageController? controller;
  final double? min;
  final double? max;
  const HealthProfileCard(
      {super.key,
      required this.isMultipleAnswer,
      required this.question,
      this.options,
      required this.questionID,
      this.controller,
      this.min,
      this.max});

  @override
  State<HealthProfileCard> createState() => _HealthProfileCardState();
}

class _HealthProfileCardState extends State<HealthProfileCard> {
  final TextEditingController _controller = TextEditingController();

  List<String> features = [
    'Age',
    'Height',
    'Weight',
    'BMI',
    'Avg. Hours of Sleep',
    'Physical Activity Hours',
    'Gender',
    'Medical Conditions',
    'Allergies',
    'Diet',
    'Exercise Routine',
    'Smoking Habits',
    'Alcohol Consumption',
    'Recreational Drug Use',
    'Stress Management',
    'Mental Health History',
    'Family History',
    'Sleep Schedule',
    'Screen Time',
    'Occupation',
  ];

  // Get Data from Firebase
  Map<String, dynamic> myFinalData = {};

  Future<void> getData() async {
    final data = FirebaseFirestore.instance.collection('users');
    var myData = await data.doc(UserAuth().userEmail).get();
    Map<String, dynamic> userData = {};
    userData = myData.data() as Map<String, dynamic>;

    for (String feature in userData.keys) {
      if (features.contains(feature)) {
        myFinalData[feature] = userData[feature];
      }
    }
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: MyColor.primaryColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.question,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                height: 1.3,
                fontWeight: FontWeight.w800,
                fontFamily: 'Raleway',
                color: MyColor.secondaryColor,
              ),
            ),
            const SizedBox(height: 26),
            if (widget.isMultipleAnswer)
              ...widget.options!.map(
                (option) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      foregroundColor: MyColor.secondaryColor,
                      backgroundColor:
                          MyColor.primaryColor.withValues(alpha: 0.45),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                        color: MyColor.secondaryColor.withValues(alpha: 0.18),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () async {
                      // Save the answer
                      final data =
                          FirebaseFirestore.instance.collection('users');
                      await data.doc(UserAuth().userEmail).set({
                        widget.questionID: option,
                      }, SetOptions(merge: true));

                      // Last question is page index 18
                      if (widget.controller!.page!.toInt() < 18) {
                        widget.controller!.nextPage(
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.easeOutCubic);
                      } else {
                        await getData();
                        debugPrint(jsonEncode(myFinalData));
                        final score = HealthScore.calculate(myFinalData);
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(UserAuth().userEmail)
                            .set({
                          // assessmentScore is the single source of truth for
                          // the profile score (legacy healthScore is no longer
                          // written; reads fall back to it for old docs).
                          'assessmentScore': score.toInt(),
                          'healthProfileCreated': true,
                        }, SetOptions(merge: true));
                        if (!context.mounted) return;
                        GoRouter.of(context)
                            .goNamed(MyAppRouteConstants.homeScreen);
                      }
                    },
                    child: Text(
                      option,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Ubuntu',
                      ),
                    ),
                  ),
                ),
              )
            else ...[
              TextFormField(
                keyboardType: TextInputType.number,
                controller: _controller,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Ubuntu',
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: MyColor.lightGreyShade.withValues(alpha: 0.5),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  hintText:
                      "Between ${widget.min!.ceil()} and ${widget.max!.ceil()}",
                  hintStyle: const TextStyle(
                    fontSize: 15,
                    fontFamily: 'Ubuntu',
                    color: Colors.black45,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: const Color(MyColorHexCode.cerise),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  final value = double.tryParse(_controller.text);
                  if (value != null &&
                      value >= widget.min! &&
                      value <= widget.max!) {
                    final data =
                        FirebaseFirestore.instance.collection('users');
                    data.doc(UserAuth().userEmail).set({
                      widget.questionID: _controller.text,
                    }, SetOptions(merge: true));
                    FocusScope.of(context).unfocus();
                    widget.controller!.nextPage(
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic);
                  } else {
                    showDialog(
                      context: context,
                      builder: (context) {
                        return AlertDialog(
                          title: const Text(
                            "Invalid Input",
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Ubuntu',
                            ),
                          ),
                          content: const Text(
                            "Please enter a valid value",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Ubuntu',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () {
                                Navigator.pop(context);
                              },
                              child: const Text(
                                "OK",
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Ubuntu',
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  }
                },
                child: const Text(
                  "Next",
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Ubuntu',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
