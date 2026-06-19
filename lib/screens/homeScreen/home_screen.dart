import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:embelia/authentication/cubit/user_data_firebase_cubit.dart';
import 'package:embelia/constants.dart';
import 'package:embelia/geminiAI/chat_bot_cubit.dart';
import 'package:embelia/routes/router.dart';
import 'package:embelia/screens/homeScreen/auth_cubit.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';

import '../../authentication/user_auth.dart';
import '../../server/user_task_model.dart';
import '../../utils/notification_service.dart';
import '../../utils/score_engine.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  NotificationServices notificationServices = NotificationServices();
  final TextEditingController _taskNameController = TextEditingController();
  final TextEditingController _taskTimeController = TextEditingController();

  /// Selected tab: 0 = Active, 1 = Recommended, 2 = History.
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final router = GoRouter.of(context);

    // Every read/write here needs a live Firebase session (the Firestore rules
    // require request.auth != null). If the session is gone — lapsed, or cleared
    // on reinstall — userEmail silently falls back to a stored email, so the
    // reads would still fire with no auth and throw unhandled permission-denied
    // errors. Bail to the login screen so the user can re-authenticate.
    if (FirebaseAuth.instance.currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) router.goNamed(MyAppRouteConstants.initialScreen);
      });
      return;
    }

    getRecommendedTaskAndAddToFirebase(context);
    notificationServices.initialiseNotification();
    final userDataCubit = BlocProvider.of<UserDataFirebaseCubit>(context);
    userDataCubit.init().then((value) {
      if (!mounted) return;
      userDataCubit.doesUserHealthProfileExist().then((exists) {
        if (!mounted) return;
        if (exists == false) {
          router.goNamed(MyAppRouteConstants.userHeathProfile);
        }
      });
    });
    UserAuth().getUserName();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      endDrawer: Drawer(
        width: MediaQuery.of(context).size.width / 1.5,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            const SizedBox(
              height: 50,
            ),
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 15.0, vertical: 10.0),
              child: Container(
                decoration: BoxDecoration(
                  // color: MyColor.lightGreyShade,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: MaterialBanner(
                    dividerColor: Colors.green,
                    surfaceTintColor: Colors.green.shade100,
                    contentTextStyle: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Ubuntu',
                      color: Colors.black,
                    ),
                    backgroundColor: Colors.green.shade100,
                    leading: const Icon(
                      Icons.verified,
                      color: Colors.green,
                    ),
                    content: const Text(
                      'Your account is verified!',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Ubuntu',
                      ),
                    ),
                    actions: [
                      IconButton(
                        onPressed: () {
                          showAdaptiveDialog(
                            context: context,
                            builder: (_) {
                              return AlertDialog(
                                title: const Text(
                                  'Account Verification',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Ubuntu'),
                                ),
                                content: const Text(
                                  'Your account is verified!',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Ubuntu',
                                      color: Colors.green,
                                      fontSize: 15),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () {
                                      Navigator.of(context).pop();
                                    },
                                    child: const Text('OK'),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                        icon: const Icon(
                          Icons.info,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(
              thickness: 2,
              endIndent: 20,
              indent: 20,
              color: Colors.black.withValues(alpha: 0.5),
            ),
            const Spacer(),
            const SizedBox(
              height: 10,
            ),
            Divider(
              thickness: 2,
              endIndent: 20,
              indent: 20,
              color: Colors.black.withValues(alpha: 0.5),
            ),
            Text(
              'Water Reminder?',
              style: GoogleFonts.ubuntu(
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(
              height: 10,
            ),
            ToggleButtons(
              onPressed: (int index) async {
                if (index == 0) {
                  await notificationServices.scheduleNotification(
                      'Reminder', 'Please have a glass of water');
                } else {
                  await notificationServices.cancelNotification();
                }
                setState(() {});
              },
              borderRadius: BorderRadius.circular(10),
              textStyle: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
              borderColor: Colors.grey,
              fillColor: Colors.grey.shade200,
              selectedColor: Colors.green,
              disabledColor: Colors.grey,
              color: Colors.black,
              isSelected: const [true, false],
              children: const [
                Icon(Icons.alarm_on_sharp),
                Icon(Icons.alarm_off_sharp),
              ],
            ),
            const SizedBox(
              height: 10,
            ),
            Divider(
              thickness: 2,
              endIndent: 20,
              indent: 20,
              color: Colors.black.withValues(alpha: 0.5),
            ),
            const SizedBox(
              height: 10,
            ),
            Row(
              children: [
                const Spacer(),
                Text(
                  'Logged in as',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.ubuntu(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(
                  width: 5,
                ),
                Text(
                  UserAuth().userName.toString().toTitleCase(),
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.ubuntu(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Colors.blue,
                  ),
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(
              height: 10,
            ),
            Divider(
              thickness: 2,
              endIndent: 20,
              indent: 20,
              color: Colors.black.withValues(alpha: 0.5),
            ),
            const SizedBox(
              height: 10,
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: Container(
                    height: 50,
                    width: 50,
                    decoration: BoxDecoration(
                      color: MyColor.lightGreyShade,
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                ),
                BlocBuilder<AuthCubit, AuthState>(
                  builder: (context, state) {
                    if (state is AuthInitial) {
                      return IconButton(
                        onPressed: () async {
                          BlocProvider.of<AuthCubit>(context).signOut(context);
                        },
                        icon: const Icon(
                          CupertinoIcons.square_arrow_left,
                          color: Colors.black,
                          size: 25,
                        ),
                      );
                    } else if (state is AuthLoading) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    } else {
                      return IconButton(
                        onPressed: () async {},
                        icon: const Icon(
                          CupertinoIcons.square_arrow_left,
                          color: Colors.black,
                          size: 25,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            Text(
              'Sign Out',
              style: GoogleFonts.ubuntu(
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(
              height: 20,
            ),
          ],
        ),
      ),
      appBar: AppBar(
        title: const Text(
          "Home",
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontFamily: 'Raleway',
            color: MyColor.secondaryColor,
          ),
        ),
        backgroundColor: MyColor.primaryColor,
        foregroundColor: MyColor.secondaryColor,
        elevation: 0,
        centerTitle: true,
      ),
      body: BlocListener<UserDataFirebaseCubit, UserDataFirebaseState>(
        // Transient completion feedback: a one-tap Undo, and a celebratory
        // note when a completion crosses into a new level.
        listenWhen: (prev, curr) =>
            curr is UserDataFirebaseLoaded &&
            (curr.justCompleted || curr.leveledUpTo != null),
        listener: (context, state) {
          if (state is! UserDataFirebaseLoaded) return;
          final leveledUp = state.leveledUpTo;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                backgroundColor: MyColor.secondaryColor,
                duration: const Duration(seconds: 4),
                content: Text(
                  leveledUp != null
                      ? 'Level up! You reached Level $leveledUp 🎉'
                      : 'Task completed',
                  style: const TextStyle(
                    fontFamily: 'Raleway',
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                action: SnackBarAction(
                  label: 'UNDO',
                  textColor: MyColor.cerise,
                  onPressed: () =>
                      context.read<UserDataFirebaseCubit>().undoCompleteTask(),
                ),
              ),
            );
        },
        child: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder:
              (BuildContext context, AsyncSnapshot<QuerySnapshot> snapshot) {
            if (snapshot.hasError) {
              return const Text('Something went wrong');
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            return ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Hey ${UserAuth().userName.toString().toTitleCase()}",
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Raleway',
                          color: MyColor.secondaryColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Let's build healthy habits",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Ubuntu',
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.local_fire_department_rounded,
                          label: 'Streak',
                          value: BlocBuilder<UserDataFirebaseCubit,
                              UserDataFirebaseState>(
                            builder: (context, state) {
                              return Text(state is UserDataFirebaseLoaded
                                  ? state.streak.toString()
                                  : '0');
                            },
                          ),
                          caption: BlocBuilder<UserDataFirebaseCubit,
                              UserDataFirebaseState>(
                            builder: (context, state) {
                              final best = state is UserDataFirebaseLoaded
                                  ? state.longestStreak
                                  : 0;
                              return Text(best > 0 ? 'best $best' : '');
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.monetization_on_rounded,
                          label: 'Coins',
                          value: BlocBuilder<UserDataFirebaseCubit,
                              UserDataFirebaseState>(
                            builder: (context, state) {
                              return Text(state is UserDataFirebaseLoaded
                                  ? state.prizeMoney.toString()
                                  : '0');
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(
                  height: 24,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    decoration: BoxDecoration(
                      color: MyColor.primaryColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: BlocBuilder<UserDataFirebaseCubit,
                        UserDataFirebaseState>(
                      builder: (context, state) {
                        if (state is UserDataFirebaseLoaded) {
                          return _WellnessCard(
                            assessment: state.healthScore,
                            xp: state.xp,
                          );
                        } else if (state is UserDataFirebaseLoading) {
                          return const SizedBox(
                            height: 180,
                            child: Center(
                              child: CircularProgressIndicator(
                                  color: MyColor.cerise),
                            ),
                          );
                        } else {
                          return const SizedBox(
                            height: 180,
                            child: Center(child: Text('—')),
                          );
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(
                  height: 20,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: MyColor.lightGreyShade,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        _TabButton(
                          label: 'Active',
                          selected: _tab == 0,
                          onTap: () => setState(() => _tab = 0),
                        ),
                        _TabButton(
                          label: 'Recommended',
                          selected: _tab == 1,
                          onTap: () => setState(() => _tab = 1),
                        ),
                        _TabButton(
                          label: 'History',
                          selected: _tab == 2,
                          onTap: () => setState(() => _tab = 2),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    if (_tab == 0) {
                      // ===== Active Tasks =====
                      return BlocBuilder<UserDataFirebaseCubit,
                          UserDataFirebaseState>(
                        builder: (context, state) {
                          if (state is UserDataFirebaseLoaded) {
                            return StreamBuilder<QuerySnapshot>(
                              stream: FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(UserAuth().userEmail)
                                  .collection('totalTask')
                                  .snapshots(),
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return const _EmptyTasks(
                                      'Something went wrong');
                                }
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(
                                      child: CircularProgressIndicator(
                                          color: MyColor.cerise),
                                    ),
                                  );
                                }
                                // Completed/missed tasks are retained as history;
                                // the active list filters client-side so legacy
                                // docs (no status field → read as active) still
                                // show.
                                final docs = snapshot.data!.docs.where((d) {
                                  final m = d.data()! as Map<String, dynamic>;
                                  return TaskRecord.fromMap(m).status ==
                                      TaskStatus.active;
                                }).toList();
                                if (docs.isEmpty) {
                                  return const _EmptyTasks('No tasks yet');
                                }
                                return ListView(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 4),
                                  children: docs.map((document) {
                                    final data = document.data()!
                                        as Map<String, dynamic>;
                                    final record = TaskRecord.fromMap(data,
                                        id: document.id);
                                    final nowMs =
                                        DateTime.now().millisecondsSinceEpoch;
                                    // Count down against the real due date so an
                                    // "end of day" pick matches the on-time
                                    // grading; warn when <20% of the window is
                                    // left.
                                    final remainingHrs =
                                        (record.dueAt - nowMs) / 3600000;
                                    final windowHrs =
                                        ((record.dueAt - record.createdAt) /
                                                3600000)
                                            .clamp(0.0001, double.infinity);
                                    final overdue = remainingHrs <= 0;
                                    final lowTime =
                                        remainingHrs < (windowHrs * 0.2);
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Material(
                                        color: MyColor.primaryColor,
                                        borderRadius: BorderRadius.circular(14),
                                        clipBehavior: Clip.antiAlias,
                                        child: CheckboxListTile(
                                          activeColor: MyColor.cerise,
                                          checkboxShape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          value: false,
                                          onChanged: (value) {
                                            BlocProvider.of<
                                                        UserDataFirebaseCubit>(
                                                    context)
                                                .completeTask(document.id);
                                          },
                                          title: Text(
                                            data['taskName'].toString(),
                                            style: const TextStyle(
                                              fontFamily: 'Raleway',
                                              fontWeight: FontWeight.w700,
                                              color: MyColor.secondaryColor,
                                            ),
                                          ),
                                          subtitle: Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              children: [
                                                _Chip(
                                                  "${record.taskTotalTime} hrs",
                                                  MyColor.secondaryColor,
                                                ),
                                                _Chip(
                                                  overdue
                                                      ? 'Overdue'
                                                      : "${remainingHrs.toStringAsFixed(1)} hrs left",
                                                  (overdue || lowTime)
                                                      ? Colors.red.shade400
                                                      : Colors.green.shade600,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                );
                              },
                            );
                          } else if (state is UserDataFirebaseLoading) {
                            return const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: MyColor.cerise),
                              ),
                            );
                          } else {
                            return const _EmptyTasks('No tasks yet');
                          }
                        },
                      );
                    } else if (_tab == 1) {
                      // ===== Recommended Tasks =====
                      return BlocBuilder<UserDataFirebaseCubit,
                          UserDataFirebaseState>(
                        builder: (context, state) {
                          if (state is UserDataFirebaseLoaded) {
                            return StreamBuilder<QuerySnapshot>(
                              stream: FirebaseFirestore.instance
                                  .collection('recommendedTasks')
                                  .snapshots(),
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return const _EmptyTasks(
                                      'Something went wrong');
                                }
                                if (snapshot.connectionState ==
                                    ConnectionState.waiting) {
                                  return const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(
                                      child: CircularProgressIndicator(
                                          color: MyColor.cerise),
                                    ),
                                  );
                                }
                                final docs = snapshot.data!.docs;
                                if (docs.isEmpty) {
                                  return const _EmptyTasks(
                                      'No recommendations yet');
                                }
                                return ListView(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 4),
                                  children: docs.map((document) {
                                    final data = document.data()!
                                        as Map<String, dynamic>;
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Material(
                                        color: MyColor.primaryColor,
                                        borderRadius: BorderRadius.circular(14),
                                        clipBehavior: Clip.antiAlias,
                                        child: ListTile(
                                          title: Text(
                                            data['taskName'].toString(),
                                            style: const TextStyle(
                                              fontFamily: 'Raleway',
                                              fontWeight: FontWeight.w700,
                                              color: MyColor.secondaryColor,
                                            ),
                                          ),
                                          subtitle: Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: _Chip(
                                              "${data['taskTotalTime']} hrs",
                                              MyColor.secondaryColor,
                                            ),
                                          ),
                                          trailing: IconButton(
                                            onPressed: () {
                                              BlocProvider.of<
                                                          UserDataFirebaseCubit>(
                                                      context)
                                                  .setTaskName(data['taskName']
                                                      .toString());
                                              final taskData = DataSchema(
                                                name: UserAuth().userName!,
                                                email: UserAuth().userEmail,
                                                taskName:
                                                    data['taskName'].toString(),
                                                taskStartTime: DateTime.now()
                                                    .millisecondsSinceEpoch,
                                                taskTotalTime:
                                                    data['taskTotalTime']
                                                        .toDouble(),
                                              );
                                              BlocProvider.of<
                                                          UserDataFirebaseCubit>(
                                                      context)
                                                  .addUserTaskData(
                                                      taskData.toMap());
                                            },
                                            icon: const Icon(
                                              Icons.add_circle,
                                              color: MyColor.cerise,
                                              size: 30,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                );
                              },
                            );
                          } else if (state is UserDataFirebaseLoading) {
                            return const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: MyColor.cerise),
                              ),
                            );
                          } else {
                            return const _EmptyTasks('No recommendations yet');
                          }
                        },
                      );
                    } else {
                      // ===== History =====
                      return const _HistoryList();
                    }
                  },
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        selectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.bold, fontFamily: 'OpenSans'),
        unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.bold, fontFamily: 'OpenSans'),
        landscapeLayout: BottomNavigationBarLandscapeLayout.linear,
        elevation: 10,
        currentIndex: 0,
        backgroundColor: Colors.white,
        selectedItemColor: MyColor.cerise,
        unselectedItemColor:
            Colors.grey, // Color of unselected item's icon and label
        selectedFontSize: 14, // Font size of the selected item's label
        unselectedFontSize: 12, // Font size of unselected items' labels
        type: BottomNavigationBarType.fixed, // Fixed type for a stable layout
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: "Home",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_rounded),
            label: "Chat",
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.question_answer),
            label: "Help",
            tooltip: "FAQ",
          ),
        ],
        onTap: (index) {
          if (index == 0) {
            GoRouter.of(context).goNamed(MyAppRouteConstants.homeScreen);
          }
          if (index == 1) {
            GoRouter.of(context).goNamed(MyAppRouteConstants.chatBotScreen);
          }
          if (index == 2) {
            GoRouter.of(context).goNamed(MyAppRouteConstants.kFAQ);
          }
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: MyColor.cerise,
        foregroundColor: Colors.white,
        onPressed: () async {
          _taskNameController.clear();
          _taskTimeController.clear();
          final cubit = BlocProvider.of<UserDataFirebaseCubit>(context);
          int dueChoice = 0; // 0 = in the time above, 1 = end of day
          String? errorText;
          showDialog(
            context: context,
            builder: (dialogContext) {
              return StatefulBuilder(
                builder: (dialogContext, setDialogState) {
                  return AlertDialog(
                    title: Text(
                      'Add Task',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.openSans(fontWeight: FontWeight.bold),
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _taskNameController,
                          keyboardType: TextInputType.name,
                          decoration: const InputDecoration(
                            suffixIcon: Icon(Icons.task),
                            hintText: 'Task name',
                          ),
                        ),
                        TextField(
                          controller: _taskTimeController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            suffix: Text('hrs'),
                            hintText: 'Time',
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Due',
                          style: TextStyle(
                            fontFamily: 'Raleway',
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: MyColor.secondaryColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('In the time above'),
                              selected: dueChoice == 0,
                              selectedColor: MyColor.cerise,
                              labelStyle: TextStyle(
                                color: dueChoice == 0
                                    ? Colors.white
                                    : MyColor.secondaryColor,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) =>
                                  setDialogState(() => dueChoice = 0),
                            ),
                            ChoiceChip(
                              label: const Text('End of day'),
                              selected: dueChoice == 1,
                              selectedColor: MyColor.cerise,
                              labelStyle: TextStyle(
                                color: dueChoice == 1
                                    ? Colors.white
                                    : MyColor.secondaryColor,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) =>
                                  setDialogState(() => dueChoice = 1),
                            ),
                          ],
                        ),
                        if (errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            errorText!,
                            style: TextStyle(
                              color: Colors.red.shade600,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          final name = _taskNameController.text.trim();
                          final hours =
                              double.tryParse(_taskTimeController.text.trim());
                          if (name.isEmpty || hours == null || hours <= 0) {
                            setDialogState(() => errorText =
                                'Enter a task name and a time in hours.');
                            return;
                          }
                          final now = DateTime.now();
                          // "In the time above" → default (now + hours); "End of
                          // day" → today 23:59 local.
                          final int? dueAt = dueChoice == 1
                              ? DateTime(
                                      now.year, now.month, now.day, 23, 59, 59)
                                  .millisecondsSinceEpoch
                              : null;
                          cubit.setTaskName(name);
                          final taskData = DataSchema(
                            name: UserAuth().userName!,
                            email: UserAuth().userEmail,
                            taskName: name,
                            taskStartTime: now.millisecondsSinceEpoch,
                            taskTotalTime: hours,
                          );
                          cubit.addUserTaskData(taskData.toMap(), dueAt: dueAt);
                          Navigator.pop(dialogContext);
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
          fontFamily: 'Ubuntu',
        ),
      ),
    );
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Text(
          message,
          style: TextStyle(
            fontFamily: 'Ubuntu',
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade500,
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(
      {required this.icon,
      required this.label,
      required this.value,
      this.caption});

  final IconData icon;
  final String label;
  final Widget value;
  final Widget? caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: MyColor.primaryColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: MyColor.cerise, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Ubuntu',
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 2),
                DefaultTextStyle(
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Ubuntu',
                    color: MyColor.secondaryColor,
                  ),
                  child: value,
                ),
                if (caption != null)
                  DefaultTextStyle(
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Ubuntu',
                      color: Colors.grey.shade500,
                    ),
                    child: caption!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? MyColor.cerise : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Raleway',
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: selected ? Colors.white : MyColor.secondaryColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Color _progressColor(int value) {
  if (value < 30) {
    return Colors.red;
  } else if (value < 40) {
    return Colors.orange;
  } else if (value < 55) {
    return Colors.blueGrey;
  } else if (value < 65) {
    return Colors.lightGreen;
  } else if (value < 90) {
    return Colors.green;
  } else {
    return Colors.green.shade900;
  }
}

String _shortDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day}/${d.month}';
}

/// The wellness ring (assessment + bounded adherence nudge over completion
/// history) plus the XP/level progress bar beneath it.
class _WellnessCard extends StatelessWidget {
  const _WellnessCard({required this.assessment, required this.xp});

  final int assessment;
  final int xp;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(UserAuth().userEmail)
              .collection('totalTask')
              .snapshots(),
          builder: (context, taskSnap) {
            // Empty/loading history → wellness == assessment (neutral): a fresh
            // user is never penalised for having no tasks yet.
            final records = (taskSnap.data?.docs ?? [])
                .map((d) =>
                    TaskRecord.fromMap(d.data()! as Map<String, dynamic>))
                .toList();
            final wellness = ScoreEngine.wellnessFromHistory(
                assessment, records,
                now: DateTime.now());
            return CircularPercentIndicator(
              animateFromLastPercent: true,
              header: const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Text(
                  "Wellness",
                  style: TextStyle(
                    color: MyColor.secondaryColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Raleway',
                  ),
                ),
              ),
              lineWidth: 12,
              backgroundColor: MyColor.lightGreyShade,
              circularStrokeCap: CircularStrokeCap.round,
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$wellness',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Ubuntu',
                      color: MyColor.secondaryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Assessment $assessment',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Raleway',
                      color: MyColor.secondaryColor.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
              radius: 86,
              progressColor: _progressColor(wellness),
              percent: (wellness / 100).clamp(0.0, 1.0),
            );
          },
        ),
        const SizedBox(height: 18),
        _LevelBar(xp: xp),
      ],
    );
  }
}

/// Level badge + progress toward the next level, derived from total xp.
class _LevelBar extends StatelessWidget {
  const _LevelBar({required this.xp});

  final int xp;

  @override
  Widget build(BuildContext context) {
    final level = ScoreEngine.levelForXp(xp);
    final base = ScoreEngine.xpForLevel(level);
    final next = ScoreEngine.xpForLevel(level + 1);
    final span = next - base;
    final into = xp - base;
    final progress = span > 0 ? (into / span).clamp(0.0, 1.0) : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: MyColor.cerise,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Level $level',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    fontFamily: 'Raleway',
                  ),
                ),
              ),
              Text(
                '$into / $span XP',
                style: TextStyle(
                  color: MyColor.secondaryColor.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  fontFamily: 'Ubuntu',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: MyColor.lightGreyShade,
              valueColor: const AlwaysStoppedAnimation(MyColor.cerise),
            ),
          ),
        ],
      ),
    );
  }
}

/// Completed-task history (status == completed), newest first.
class _HistoryList extends StatelessWidget {
  const _HistoryList();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(UserAuth().userEmail)
          .collection('totalTask')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _EmptyTasks('Something went wrong');
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: CircularProgressIndicator(color: MyColor.cerise),
            ),
          );
        }
        final records = snapshot.data!.docs
            .map((d) =>
                TaskRecord.fromMap(d.data()! as Map<String, dynamic>, id: d.id))
            .where((r) => r.status == TaskStatus.completed)
            .toList()
          ..sort((a, b) => (b.completedAt ?? 0).compareTo(a.completedAt ?? 0));
        if (records.isEmpty) {
          return const _EmptyTasks('No completed tasks yet');
        }
        return ListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          children: records.map((r) {
            final onTime = r.onTime ?? true;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: MyColor.primaryColor,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(
                    Icons.check_circle_rounded,
                    color:
                        onTime ? Colors.green.shade600 : Colors.amber.shade700,
                  ),
                  title: Text(
                    r.taskName,
                    style: const TextStyle(
                      fontFamily: 'Raleway',
                      fontWeight: FontWeight.w700,
                      color: MyColor.secondaryColor,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _Chip(
                          onTime ? 'On time' : 'Late',
                          onTime
                              ? Colors.green.shade600
                              : Colors.amber.shade800,
                        ),
                        if (r.completedAt != null)
                          _Chip(_shortDate(r.completedAt!),
                              MyColor.secondaryColor),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

Future<void> getRecommendedTaskAndAddToFirebase(BuildContext context) async {
  // Capture the cubits before any await so we never touch BuildContext across
  // an async gap. Both are app-level providers, so they outlive this screen.
  final userDataCubit = BlocProvider.of<UserDataFirebaseCubit>(context);
  final chatBotCubit = BlocProvider.of<ChatBotCubit>(context);

  // Generate 3 fresh Gemini starter tasks whenever the user has no tasks (and a
  // health profile exists, since the prompt is derived from it). Skips while
  // they already have tasks — so no quota re-burn — and re-fires if they later
  // clear them all. The "no tasks" gate also makes a partial write safe: any
  // task already saved leaves the user non-empty, so it won't regenerate.
  if (!await userDataCubit.shouldGenerateRecommendedTasks()) return;

  // Load the health data the recommendation prompt is built from.
  await chatBotCubit.getUserDataForGemini();

  final tasks = await chatBotCubit.getRecommendationTasks();
  if (tasks.isEmpty) return; // Gemini failed/quota-blocked — retry next mount.

  for (int i = 0; tasks.containsKey('taskName$i'); i++) {
    final length = (tasks['taskLength$i'] as num?)?.toDouble() ?? 1.0;
    await addRecommendedTask(
        userDataCubit, tasks['taskName$i'].toString(), length);
  }
}

Future<void> addRecommendedTask(
    UserDataFirebaseCubit cubit, String taskName, double taskTotalTime) async {
  // addUserTaskData rebuilds the record from the cubit's instance taskName (set
  // via setTaskName) and skips the write when it is empty, so it must be set
  // first. The doc itself now gets a Firestore auto id, not the task name.
  cubit.setTaskName(taskName);

  final taskData = DataSchema(
    name: UserAuth().userName!,
    email: UserAuth().userEmail,
    taskName: taskName,
    taskStartTime: DateTime.now().millisecondsSinceEpoch,
    taskTotalTime: taskTotalTime,
  );

  await cubit.addUserTaskData(taskData.toMap());
}
