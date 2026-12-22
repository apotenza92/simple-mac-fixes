import Testing
@testable import SimpleMacFixesCore

@Test func updateScheduleDefaultsAndChoices() {
    #expect(UpdateCheckSchedule.resolve(saved: nil, automaticChecksEnabled: true) == .startup)
    #expect(UpdateCheckSchedule.resolve(saved: "weekly", automaticChecksEnabled: true) == .weekly)
    #expect(UpdateCheckSchedule.resolve(saved: "startup", automaticChecksEnabled: true) == .startup)
    #expect(UpdateCheckSchedule.resolve(saved: "startup", automaticChecksEnabled: false) == .never)
}

@Test func dailyAndMonthlySchedulesPersistAndUseTheirIntervals() {
    for choice in [UpdateCheckSchedule.daily, .monthly] {
        #expect(UpdateCheckSchedule.resolve(saved: choice.rawValue, automaticChecksEnabled: true) == choice)
    }
    #expect(UpdateCheckSchedule.daily.interval == 86400)
    #expect(UpdateCheckSchedule.weekly.interval == 604800)
    #expect(UpdateCheckSchedule.monthly.interval == 2592000)
}
