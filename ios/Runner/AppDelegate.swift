import Flutter
import HealthKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let health = HealthReader()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "embelia/health", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [health] call, result in health.handle(call, result) }
  }
}

/// Reads sleep and activity from Apple Health. It never writes to it.
/// The Dart side is lib/features/health/phone_health.dart.
final class HealthReader {
  private let store = HKHealthStore()
  private let sleep = HKCategoryType(.sleepAnalysis)
  private let steps = HKQuantityType(.stepCount)
  private let exercise = HKQuantityType(.appleExerciseTime)

  func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard HKHealthStore.isHealthDataAvailable() else { return result(nil) }
    let done = { (value: Any?) in DispatchQueue.main.async { result(value) } }
    switch call.method {
    case "connect":
      // Success means the user was asked. Apple never says what they chose.
      store.requestAuthorization(toShare: [], read: [sleep, steps, exercise]) { asked, _ in
        done(asked)
      }
    case "day":
      guard let times = call.arguments as? [Double], times.count == 4 else { return result(nil) }
      let at = times.map { Date(timeIntervalSince1970: $0 / 1000) }
      day(night: DateInterval(start: at[0], end: at[1]), active: DateInterval(start: at[2], end: at[3]), done)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func day(night: DateInterval, active: DateInterval, _ done: @escaping (Any?) -> Void) {
    let group = DispatchGroup()
    let lock = NSLock()
    var answer: [String: Double] = [:]
    var activeMinutes: [Double] = []

    group.enter()
    samples(sleep, night) { found in
      // 1, 3, 4 and 5 are the kinds of sleep. 0 is only being in bed, 2 is awake.
      let asleep = found.filter { [1, 3, 4, 5].contains(($0 as? HKCategorySample)?.value ?? 0) }
      lock.lock()
      if !asleep.isEmpty { answer["sleep"] = Self.covered(asleep, night) / 3600 }
      lock.unlock()
      group.leave()
    }

    // An Apple Watch counts exercise minutes.
    group.enter()
    let within = HKQuery.predicateForSamples(withStart: active.start, end: active.end)
    store.execute(
      HKStatisticsQuery(quantityType: exercise, quantitySamplePredicate: within, options: .cumulativeSum) {
        _, stats, _ in
        lock.lock()
        if let sum = stats?.sumQuantity() { activeMinutes.append(sum.doubleValue(for: .minute())) }
        lock.unlock()
        group.leave()
      })

    // A phone alone only counts steps. 100 a minute is a brisk walk.
    group.enter()
    samples(steps, active) { found in
      let brisk = found.filter {
        let minutes = $0.endDate.timeIntervalSince($0.startDate) / 60
        let count = ($0 as? HKQuantitySample)?.quantity.doubleValue(for: .count()) ?? 0
        return minutes > 0 && count / minutes >= 100
      }
      lock.lock()
      if !found.isEmpty { activeMinutes.append(Self.covered(brisk, active) / 60) }
      lock.unlock()
      group.leave()
    }

    group.notify(queue: .main) {
      if let most = activeMinutes.max() { answer["minutes"] = most }
      done(answer)
    }
  }

  private func samples(_ type: HKSampleType, _ time: DateInterval, _ use: @escaping ([HKSample]) -> Void) {
    let within = HKQuery.predicateForSamples(withStart: time.start, end: time.end)
    store.execute(
      HKSampleQuery(
        sampleType: type, predicate: within, limit: HKObjectQueryNoLimit, sortDescriptors: nil
      ) { _, found, _ in use(found ?? []) })
  }

  /// Seconds of `time` covered by the samples. A phone and a watch often record
  /// the same minutes, so overlaps count once.
  private static func covered(_ samples: [HKSample], _ time: DateInterval) -> TimeInterval {
    var total: TimeInterval = 0
    var reached = time.start
    for s in samples.sorted(by: { $0.startDate < $1.startDate }) {
      let start = max(s.startDate, reached)
      let end = min(s.endDate, time.end)
      if end > start {
        total += end.timeIntervalSince(start)
        reached = end
      }
    }
    return total
  }
}
