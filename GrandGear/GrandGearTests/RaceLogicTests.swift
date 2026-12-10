@testable import GrandGear
import GrandGearSim
import XCTest

final class RaceLogicTests: XCTestCase {
    private func goldenFinish(_ id: String) throws -> Double {
        guard let races = try Json.parse(try SharedData.text("sim/golden/races.json")).object?["races"]?.array,
              let race = races.first(where: { $0.object?["id"]?.string == id })?.object else {
            throw SimError("golden: \(id) is missing")
        }
        return try double(race["result"]?.object?["timeFinish"], "\(id) timeFinish")
    }

    private func heldGasFinish(frames: [Double], carIndex: Int = 0, distanceM: Double = Sim.halfMileM) throws -> Double? {
        var data = try GameData.load(preferredLanguages: ["en"])
        data.carIndex = carIndex
        let runner = try RaceRunner(car: data.car, distanceM: distanceM, autoShift: true, suspension: data.suspension)
        var frame = 0
        while !runner.race.finished {
            runner.advance(delta: frames[frame % frames.count], gas: true)
            frame += 1
        }
        return runner.race.result().timeFinish
    }

    func testHeldGasRunOnTheScreenLoopMatchesTheGoldenRace() throws {
        let golden = try goldenFinish("kaze_sx2.half.auto_suspension")
        XCTAssertEqual(try heldGasFinish(frames: [1.0 / 60.0])?.bitPattern, golden.bitPattern)
        XCTAssertEqual(try heldGasFinish(frames: [1.0 / 60.0, 0.031, 0.004, 0.25])?.bitPattern, golden.bitPattern)
    }

    func testEveryMenuChoiceRunsItsGoldenRace() throws {
        for (index, id) in GameData.carIds.enumerated() {
            for (name, distanceM) in [("half", Sim.halfMileM), ("mile", Sim.mileM)] {
                let golden = try goldenFinish("\(id).\(name).auto_suspension")
                XCTAssertEqual(try heldGasFinish(frames: [1.0 / 60.0], carIndex: index, distanceM: distanceM)?.bitPattern, golden.bitPattern, "\(id) \(name)")
            }
        }
    }

    func testMenuCardShowsTheNumbersOfTheChosenCar() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        XCTAssertEqual(data.cars.map(\.config.id), GameData.carIds)
        let cards = data.cars.indices.map { MenuCard(data: data, index: $0) }
        let kaze = data.cars[0].config
        XCTAssertEqual(cards[0].name, "Kaze SX-2")
        XCTAssertEqual(cards[0].specs, "\(Int(kaze.body.massKg)) kg  RWD  \(kaze.transmission.gearRatios.count) gears")
        XCTAssertEqual(cards[0].values, ["\(Int(data.cars[0].peakTorqueNm.rounded())) Nm", "\(Int(kaze.body.massKg)) kg", "\(Int(kaze.engine.redlineRpm)) rpm"])
        XCTAssertEqual(data.cars[0].peakTorqueNm, 352, accuracy: 1)
        for stat in 0..<3 {
            let shares = cards.map { $0.shares[stat] }
            XCTAssertEqual(shares.max(), 1)
            XCTAssertTrue(shares.allSatisfy { $0 >= MenuCard.minShare && $0 <= 1 })
        }
        XCTAssertTrue(MenuCard(data: data, index: 3).specs.contains("AWD"))
        XCTAssertEqual(MenuCard.metres(data.texts, Sim.halfMileM), "805 m")
        XCTAssertEqual(MenuCard.metres(data.texts, Sim.mileM), "1609 m")
    }

    func testPluralFormsFollowTheLanguage() throws {
        XCTAssertEqual([1, 2, 5, 11, 12, 21, 22, 25].map { Texts.pluralForm(language: "ru", $0) }, ["one", "few", "many", "many", "many", "one", "few", "many"])
        XCTAssertEqual([0, 1, 2, 11].map { Texts.pluralForm(language: "en", $0) }, ["other", "one", "other", "other"])
        let russian = try GameData.load(preferredLanguages: ["ru"]).texts
        XCTAssertEqual(russian.plural("grand_gear_menu_car_gears", 5), "5 передач")
        XCTAssertEqual(russian.plural("grand_gear_menu_car_gears", 4), "4 передачи")
        let english = try GameData.load(preferredLanguages: ["en"]).texts
        XCTAssertEqual(english.plural("grand_gear_menu_car_gears", 6), "6 gears")
        XCTAssertEqual(english.plural("grand_gear_menu_car_gears", 1), "1 gear")
    }

    func testRaceDoesNotMoveUntilGasIsPressed() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let runner = try RaceRunner(car: data.car, distanceM: Sim.halfMileM, autoShift: true, suspension: data.suspension)
        runner.advance(delta: 1, gas: false)
        XCTAssertFalse(runner.started)
        XCTAssertEqual(runner.race.time, 0)
    }

    func testTextsParseFormatAndFallBack() {
        let english = Texts.parse("# note\nrun={0}: {1}\ntime = {0} s\nonly_english=YES\n")
        let texts = Texts(language: "ru", table: Texts.parse("time={0} с\n"), fallback: english)
        XCTAssertEqual(texts.format("run", "Kaze SX-2", "HALF MILE"), "Kaze SX-2: HALF MILE")
        XCTAssertEqual(texts.format("time", texts.number(22.3207)), "22,32 с")
        XCTAssertEqual(texts.number(1609.344, digits: 0), "1609")
        XCTAssertEqual(texts.number(1609.344, digits: 1), "1609,3")
        XCTAssertEqual(texts.get("only_english"), "YES")
        XCTAssertEqual(texts.get("absent"), "absent")
        XCTAssertEqual(Texts.language(preferred: ["ru-RU", "en-US"]), "ru")
        XCTAssertEqual(Texts.language(preferred: ["de-DE"]), "en")
    }

    func testRaceScreenTextsExistInBothLanguages() throws {
        let keys = [
            "grand_gear_race_button_gas", "grand_gear_race_button_up", "grand_gear_race_button_down", "grand_gear_race_button_auto",
            "grand_gear_race_button_retry", "grand_gear_race_hud_kmh", "grand_gear_race_hud_mph", "grand_gear_race_hud_distance",
            "grand_gear_race_hud_time", "grand_gear_race_hint_start", "grand_gear_race_result_title", "grand_gear_race_result_eighth",
            "grand_gear_race_result_quarter", "grand_gear_race_result_speed", "grand_gear_race_result_max_rpm", "grand_gear_race_result_knock",
            "grand_gear_race_cluster_rpm_unit", "grand_gear_race_cluster_speed_unit", "grand_gear_race_hud_distance_label",
            "grand_gear_race_hud_time_label", "grand_gear_race_result_run", "grand_gear_menu_button_half_mile",
            "grand_gear_menu_button_mile", "grand_gear_menu_button_start", "grand_gear_menu_title", "grand_gear_menu_section_car",
            "grand_gear_menu_section_distance", "grand_gear_menu_distance_m", "grand_gear_menu_car_specs", "grand_gear_menu_stat_torque",
            "grand_gear_menu_stat_mass", "grand_gear_menu_stat_redline", "grand_gear_garage_stats_torque_value",
            "grand_gear_garage_stats_mass_value", "grand_gear_garage_stats_redline_value", "grand_gear_race_button_menu",
            "grand_gear_race_button_leave", "grand_gear_common_button_back",
            "grand_gear_race_button_view_cockpit", "grand_gear_race_button_view_side", "grand_gear_race_cockpit_oil",
            "grand_gear_race_cockpit_bar", "grand_gear_dyno_read_gear", "grand_gear_dyno_read_rpm", "grand_gear_dyno_read_speed",
            "grand_gear_dyno_read_torque", "grand_gear_dyno_read_power", "grand_gear_dyno_title", "grand_gear_dyno_chart_engine",
            "grand_gear_dyno_chart_traction", "grand_gear_dyno_unit_nm", "grand_gear_dyno_unit_kw", "grand_gear_dyno_unit_kn",
            "grand_gear_dyno_unit_kmh", "grand_gear_dyno_axis_krpm", "grand_gear_dyno_button_up", "grand_gear_dyno_button_gas",
            "grand_gear_dyno_button_auto", "grand_gear_dyno_button_on", "grand_gear_dyno_button_off", "grand_gear_dyno_button_again",
            "grand_gear_dyno_status_start", "grand_gear_dyno_status_start_hint", "grand_gear_dyno_status_start_auto_hint",
            "grand_gear_dyno_status_run", "grand_gear_dyno_status_done", "grand_gear_dyno_status_aborted", "grand_gear_dyno_limiter",
            "grand_gear_dyno_peak_torque_chart", "grand_gear_dyno_peak_power_chart", "grand_gear_dyno_result_title",
            "grand_gear_dyno_result_aborted", "grand_gear_dyno_result_peak_torque", "grand_gear_dyno_result_peak_torque_value",
            "grand_gear_dyno_result_peak_power", "grand_gear_dyno_result_peak_power_value", "grand_gear_dyno_result_head_shift",
            "grand_gear_dyno_result_head_yours", "grand_gear_dyno_result_head_best", "grand_gear_dyno_result_head_diff",
            "grand_gear_dyno_result_shift", "grand_gear_dyno_result_best_limiter", "grand_gear_dyno_result_note",
            "grand_gear_garage_button_dyno",
            "grand_gear_tune_title", "grand_gear_tune_probe_title", "grand_gear_tune_probe_quiet", "grand_gear_tune_knock",
            "grand_gear_tune_rollback", "grand_gear_tune_read_ign", "grand_gear_tune_sensor", "grand_gear_tune_ign_value",
            "grand_gear_tune_probe_press", "grand_gear_tune_probe_late", "grand_gear_tune_probe_early", "grand_gear_tune_probe_note",
            "grand_gear_tune_probe_next", "grand_gear_tune_fail_title", "grand_gear_tune_fail_text_1", "grand_gear_tune_fail_text_2",
            "grand_gear_tune_fail_button", "grand_gear_tune_paused", "grand_gear_tune_zone_range", "grand_gear_tune_fuel", "grand_gear_tune_ign",
            "grand_gear_tune_runs_left", "grand_gear_tune_tune_hint", "grand_gear_tune_reset", "grand_gear_tune_run2", "grand_gear_tune_check_title",
            "grand_gear_tune_check_run", "grand_gear_tune_legend_new", "grand_gear_tune_result_title", "grand_gear_tune_result_gain",
            "grand_gear_tune_result_rating", "grand_gear_tune_rating_weak", "grand_gear_tune_rating_normal", "grand_gear_tune_rating_good",
            "grand_gear_tune_rating_excellent", "grand_gear_tune_result_margin", "grand_gear_tune_result_warn", "grand_gear_tune_result_flash",
            "grand_gear_tune_result_cancel", "grand_gear_tune_probe_none", "grand_gear_tune_intro_skip", "grand_gear_tune_intro_next",
            "grand_gear_tune_intro_start", "grand_gear_tune_intro_counter", "grand_gear_tune_intro_1_title", "grand_gear_tune_intro_1_a",
            "grand_gear_tune_intro_1_b", "grand_gear_tune_intro_2_title", "grand_gear_tune_intro_2_a", "grand_gear_tune_intro_2_b",
            "grand_gear_tune_intro_3_title", "grand_gear_tune_intro_3_a", "grand_gear_tune_intro_3_b", "grand_gear_tune_leave_title",
            "grand_gear_tune_leave_text", "grand_gear_tune_leave_stay", "grand_gear_tune_leave_go", "grand_gear_dyno_legend_factory",
            "grand_gear_tune_count_hint", "grand_gear_tune_warmup", "grand_gear_tune_sensor_quiet", "grand_gear_tune_coach_1",
            "grand_gear_tune_coach_2", "grand_gear_tune_cylinder", "grand_gear_tune_afr_lean", "grand_gear_tune_afr_normal", "grand_gear_tune_afr_rich",
            "grand_gear_garage_enter_novice", "grand_gear_garage_enter_master", "grand_gear_garage_enter_limit", "grand_gear_garage_enter_no_gain",
            "grand_gear_flash_title", "grand_gear_flash_hint", "grand_gear_flash_button", "grand_gear_flash_legend_red", "grand_gear_flash_legend_grey",
            "grand_gear_flash_legend_blue", "grand_gear_flash_legend_purple", "grand_gear_flash_percent", "grand_gear_flash_attempts",
            "grand_gear_flash_grey_hit", "grand_gear_flash_purple_note", "grand_gear_flash_leave_text", "grand_gear_flash_result_title",
            "grand_gear_flash_result_burned", "grand_gear_flash_result_nothing", "grand_gear_flash_result_blue", "grand_gear_flash_result_purple",
            "grand_gear_flash_result_kept", "grand_gear_flash_potential", "grand_gear_flash_master_mark", "grand_gear_flash_row_torque",
            "grand_gear_flash_row_power", "grand_gear_flash_row_half", "grand_gear_flash_value_torque", "grand_gear_flash_value_power",
            "grand_gear_flash_value_half", "grand_gear_tune_fail_button",
"grand_gear_race_hud_kmh_label", "grand_gear_race_hud_mph_label",
            "grand_gear_hub_spot_garage", "grand_gear_garage_credits_label", "grand_gear_menu_reward", "grand_gear_menu_full_rewards",
            "grand_gear_menu_of", "grand_gear_common_reward_limit", "grand_gear_race_result_limit", "grand_gear_race_result_reward_label",
            "grand_gear_race_result_balance", "grand_gear_race_result_full_rewards_left", "grand_gear_garage_stock",
            "grand_gear_garage_locked", "grand_gear_garage_stock_max", "grand_gear_garage_buy_price", "grand_gear_garage_buy_balance",
            "grand_gear_garage_buy_after", "grand_gear_garage_buy_stock", "grand_gear_garage_buy_confirm", "grand_gear_garage_buy_cancel",
            "grand_gear_garage_buy_hint", "grand_gear_common_soon", "grand_gear_garage_part_ecu_name", "grand_gear_garage_part_ecu_desc",
            "grand_gear_garage_part_gear_name", "grand_gear_garage_part_gear_desc", "grand_gear_garage_part_spring_name",
            "grand_gear_garage_part_spring_desc", "grand_gear_garage_button_stock", "grand_gear_hub_spot_box",
            "grand_gear_box_title", "grand_gear_box_tab_entry", "grand_gear_box_tab_boxes", "grand_gear_box_day_label",
            "grand_gear_box_day_left", "grand_gear_box_streak", "grand_gear_box_button_claim", "grand_gear_box_button_claim_done",
            "grand_gear_box_button_open", "grand_gear_box_button_close", "grand_gear_box_boxes_hint", "grand_gear_box_slot_empty",
            "grand_gear_box_slot_waiting", "grand_gear_box_slot_opening", "grand_gear_box_daily_box", "grand_gear_box_daily_box_queued",
            "grand_gear_box_day_shard", "grand_gear_box_day_part", "grand_gear_box_day_box", "grand_gear_box_day_parts",
            "grand_gear_box_day_rare", "grand_gear_box_daily_shard", "grand_gear_box_daily_parts", "grand_gear_box_daily_gift",
            "grand_gear_box_daily_stock_credits", "grand_gear_box_kind_bronze", "grand_gear_box_kind_silver", "grand_gear_box_kind_gold",
            "grand_gear_box_button_odds", "grand_gear_box_queue", "grand_gear_box_odds_title", "grand_gear_box_odds_source_bronze",
            "grand_gear_box_odds_source_silver", "grand_gear_box_odds_source_gold", "grand_gear_box_odds_head",
            "grand_gear_box_odds_credits", "grand_gear_box_odds_shards", "grand_gear_box_odds_consumables", "grand_gear_box_odds_parts",
            "grand_gear_box_odds_always", "grand_gear_box_odds_bonus", "grand_gear_box_odds_no_bonus", "grand_gear_box_odds_note",
            "grand_gear_box_reveal_title", "grand_gear_box_reveal_credits", "grand_gear_box_reveal_shard",
            "grand_gear_race_result_box", "grand_gear_race_result_box_full", "grand_gear_menu_box_first", "grand_gear_menu_box_tomorrow",
            "grand_gear_menu_box_no_slot", "grand_gear_stock_title", "grand_gear_stock_tier_common", "grand_gear_stock_tier_rare",
            "grand_gear_stock_tier_epic", "grand_gear_stock_shards", "grand_gear_stock_assemble", "grand_gear_stock_assembled",
            "grand_gear_stock_full", "grand_gear_stock_insurance_name", "grand_gear_stock_insurance_text",
            "grand_gear_stock_extra_try_name", "grand_gear_stock_extra_try_text", "grand_gear_stock_merge",
            "grand_gear_stock_merge_wait", "grand_gear_stock_merge_hint", "grand_gear_merge_title", "grand_gear_merge_goal",
            "grand_gear_merge_hint", "grand_gear_merge_legend_green", "grand_gear_merge_legend_blue", "grand_gear_merge_legend_purple",
            "grand_gear_merge_legend_miss", "grand_gear_merge_button_start", "grand_gear_merge_button_stop",
            "grand_gear_merge_button_done", "grand_gear_merge_result_merged", "grand_gear_merge_result_refund",
            "grand_gear_merge_result_missed", "grand_gear_merge_result_refused",
        ]
        let english = try GameData.load(preferredLanguages: ["en"]).texts
        let russian = try GameData.load(preferredLanguages: ["ru"]).texts
        for key in keys {
            XCTAssertNotEqual(english.get(key), key)
            XCTAssertNotEqual(russian.get(key), key)
        }
        XCTAssertNotEqual(english.get("grand_gear_race_button_gas"), russian.get("grand_gear_race_button_gas"))
    }

    func testLeverRestsInTheMiddleWhileTheGearChanges() {
        XCTAssertEqual(GearLever.slot(gearIndex: 0, shifting: true), GearLever.neutral)
        XCTAssertEqual(GearLever.slot(gearIndex: 4, shifting: true), GearLever.neutral)
        XCTAssertEqual(GearLever.column(GearLever.neutral), 0)
        XCTAssertEqual(GearLever.row(GearLever.neutral), 0)
    }

    func testOddGearsAreUpEvenGearsAreDownAndPairsGoLeftToRight() {
        XCTAssertEqual((0..<GearLever.slots).map(GearLever.column), [0, -1, -1, 0, 0, 1, 1])
        XCTAssertEqual((0..<GearLever.slots).map(GearLever.row), [0, 1, -1, 1, -1, 1, -1])
        for gear in 1...6 { XCTAssertEqual(GearLever.slot(gearIndex: gear - 1, shifting: false), gear) }
        XCTAssertEqual(GearLever.slot(gearIndex: 9, shifting: false), 6)
        XCTAssertEqual(GearLever.slot(gearIndex: -3, shifting: false), 1)
    }

    func testKnobShowsReverseOnFiveSpeedAndSixthOnSixSpeedAndLightsOnlyTheEngagedGear() {
        let all = Array(0..<GearLever.labels)
        XCTAssertEqual(all.filter { GearLever.labelShown($0, gearCount: 5) }, [0, 1, 2, 3, 4, GearLever.labelReverse])
        XCTAssertEqual(all.filter { GearLever.labelShown($0, gearCount: 6) }, [0, 1, 2, 3, 4, GearLever.labelSixth])
        XCTAssertTrue(all.allSatisfy { !GearLever.labelLit($0, slot: GearLever.neutral) })
        for gear in 1...5 { XCTAssertEqual(all.filter { GearLever.labelLit($0, slot: gear) }, [gear - 1]) }
        XCTAssertEqual(all.filter { GearLever.labelLit($0, slot: 6) }, [GearLever.labelSixth])
    }

    func testCockpitArtIsWholeAndEveryCarFitsTheLever() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let art = data.cockpit
        XCTAssertEqual(art.cluster.size, CGSize(width: 1500, height: 1000))
        XCTAssertTrue(art.cluster.back.count > 500 && !art.knob.isEmpty)
        XCTAssertTrue(art.lever.allSatisfy { $0.count > 10 })
        XCTAssertTrue(art.labels.allSatisfy { !$0.plain.isEmpty && !$0.lit.isEmpty })
        XCTAssertTrue(art.knobReach > 10 && art.knobLift > 10)
        XCTAssertEqual(Set(art.words.map(\.textKey)), Set(CockpitArt.wordTexts.values))
        for car in data.cars { XCTAssertTrue((5...6).contains(car.config.transmission.gearRatios.count), car.config.id) }
    }

    func testCockpitKeepsTheDialsAndTheKnobOnScreenAtEveryPhoneWidth() throws {
        let art = try GameData.load(preferredLanguages: ["en"]).cockpit
        let knob = Art.bounds(art.knob)
        for visible in [1280.0, 1386.0, 1560.0] as [CGFloat] {
            let frame = CabinFrame(visible: visible, art: art.cluster.size)
            XCTAssertLessThanOrEqual(frame.bottom, 0, "\(visible)")
            XCTAssertEqual(frame.left, (visible - Board.w) / 2, "\(visible)")
            XCTAssertGreaterThanOrEqual(frame.bottom + art.cluster.size.height * frame.k, Board.h, "\(visible)")
            for dial in [art.cluster.tach, art.cluster.speed] {
                XCTAssertTrue(frame.shows(artY: dial.centre.y - 80) && frame.shows(artY: dial.centre.y + 80), "\(visible)")
            }
            XCTAssertTrue(frame.shows(artY: knob.midY - art.knobLift) && frame.shows(artY: knob.maxY + art.knobLift), "\(visible)")
        }
        XCTAssertEqual(CabinFrame(visible: Board.w, art: art.cluster.size).bottom, -CockpitRoad.drop)
    }

    func testBrokenCockpitArtIsAnError() throws {
        let assets = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil))
        let whole = try String(contentsOf: assets.appendingPathComponent("race/cockpit.json"), encoding: .utf8)
        XCTAssertNoThrow(try CockpitArt(json: whole))
        XCTAssertThrowsError(try CockpitArt(json: "[]"))
        XCTAssertThrowsError(try CockpitArt(json: whole.replacingOccurrences(of: "\"knobStep\"", with: "\"knobStop\"")))
        XCTAssertThrowsError(try CockpitArt(json: whole.replacingOccurrences(of: "\"key\":\"oil\"", with: "\"key\":\"fuel\"")))
    }

    func testGaugeScalesFollowTheCar() throws {
        let car = try GameData.load(preferredLanguages: ["en"]).car
        XCTAssertEqual(Gauges.tachMaxRpm(redlineRpm: car.engine.redlineRpm), 8000)
        XCTAssertEqual(Gauges.tachMaxRpm(redlineRpm: 8000), 9000)
        XCTAssertEqual(Gauges.speedMaxKmh(topSpeedKmh: Gauges.topSpeedKmh(car)), 280)
        XCTAssertEqual(Gauges.speedMaxKmh(topSpeedKmh: 180), 240)
        XCTAssertEqual(Gauges.speedMaxKmh(topSpeedKmh: 370), 400)
        XCTAssertEqual(Gauges.angle(value: 4000, max: 8000, zeroDeg: 220, sweepDeg: 260), 90)
    }

    func testShiftLampsStepUpToTheShiftLight() throws {
        let data = try GameData.load(preferredLanguages: ["en"])
        let light = data.car.shiftLightRpm
        XCTAssertEqual(data.shiftLights.shown(car: data.car, rpm: 3000, seconds: 0), 0)
        XCTAssertEqual(data.shiftLights.shown(car: data.car, rpm: light - 1, seconds: 0), 2)
        XCTAssertEqual(data.shiftLights.shown(car: data.car, rpm: light, seconds: 0), 3)
    }

    func testBrokenShiftLightsAndColoursAreErrors() {
        XCTAssertNoThrow(try ShiftLights(json: #"{"stepsBelow":[0.07,0.035],"blinkAbove":0.02,"blinkHz":8}"#))
        XCTAssertThrowsError(try ShiftLights(json: #"{"stepsBelow":[0.035,0.07],"blinkAbove":0.02,"blinkHz":8}"#))
        XCTAssertThrowsError(try ShiftLights(json: #"{"stepsBelow":[0.07,"x",0.035],"blinkAbove":0.02,"blinkHz":8}"#))
        XCTAssertNoThrow(try Art.color("a2eec8", "test"))
        XCTAssertNoThrow(try Art.color("a2eec880", "test"))
        XCTAssertThrowsError(try Art.color("a2eec8fg", "test"))
        XCTAssertThrowsError(try Art.color("fff", "test"))
    }

    func testSharedTextsNeedNoEscapes() throws {
        let folder = try XCTUnwrap(Bundle.main.url(forResource: "assets", withExtension: nil)).appendingPathComponent("i18n")
        for file in ["strings.properties", "strings_ru.properties"] {
            let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            XCTAssertFalse(text.contains("\\"), "\(file) has a backslash escape that Texts.parse does not read")
        }
    }

    func testEngineMixCrossfadesBetweenBands() {
        var mix = EngineMix(redlineRpm: 7200)
        mix.at(rpm: mix.natives[0])
        XCTAssertEqual(mix.weights, [1, 0, 0])
        mix.at(rpm: 7200)
        XCTAssertEqual(mix.weights, [0, 0, 1])
        XCTAssertEqual(mix.pitches[2], 1.85, accuracy: 1e-9)
        mix.at(rpm: (mix.natives[0] * mix.natives[1]).squareRoot())
        XCTAssertEqual(mix.weights[0], mix.weights[1], accuracy: 1e-9)
        XCTAssertEqual(mix.weights[0] * mix.weights[0] + mix.weights[1] * mix.weights[1], 1, accuracy: 1e-9)
    }
}
