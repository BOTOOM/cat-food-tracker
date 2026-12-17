package app

import (
	"testing"
	"time"
)

func TestCountScheduledPortions(t *testing.T) {
	location := time.FixedZone("COT", -5*60*60)
	schedules := []FeedingScheduleVersion{
		{TimeOfDay: "07:00:00", Portions: 2, PortionWeightG: 10, Active: true},
		{TimeOfDay: "19:30:00", Portions: 1, PortionWeightG: 10, Active: true},
	}
	start := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, location)

	portions, grams := countScheduledPortions(schedules, start, end, location)
	if portions != 3 {
		t.Fatalf("expected 3 portions, got %d", portions)
	}
	if grams != 30 {
		t.Fatalf("expected 30 grams, got %v", grams)
	}
}

func TestCountScheduledPortionsExcludesBoundaryStart(t *testing.T) {
	location := time.UTC
	schedules := []FeedingScheduleVersion{{TimeOfDay: "07:00", Portions: 1, PortionWeightG: 10, Active: true}}
	start := time.Date(2026, 12, 2, 7, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 7, 0, 0, 0, location)

	portions, _ := countScheduledPortions(schedules, start, end, location)
	if portions != 1 {
		t.Fatalf("expected only the ending boundary event, got %d", portions)
	}
}

func TestScheduledPortionsUseVersionActiveAtEachEvent(t *testing.T) {
	location := time.UTC
	changeAt := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedules := []FeedingScheduleVersion{
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true, EffectiveFrom: time.Date(2026, 12, 1, 0, 0, 0, 0, location), EffectiveTo: &changeAt},
		{TimeOfDay: "08:00", Portions: 2, PortionWeightG: 10, Active: true, EffectiveFrom: changeAt},
	}
	start := time.Date(2026, 12, 2, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 5, 0, 0, 0, 0, location)

	portions, grams := countScheduledPortions(schedules, start, end, location)

	if portions != 5 || grams != 50 {
		t.Fatalf("expected one old portion plus two days of two new portions, got %d portions and %v grams", portions, grams)
	}
}

func TestDeletedScheduleStopsApplyingAfterVersionEnds(t *testing.T) {
	location := time.UTC
	deletedAt := time.Date(2026, 12, 3, 12, 0, 0, 0, location)
	schedules := []FeedingScheduleVersion{
		{TimeOfDay: "20:00", Portions: 1, PortionWeightG: 10, Active: true, EffectiveFrom: time.Date(2026, 12, 1, 0, 0, 0, 0, location), EffectiveTo: &deletedAt},
	}
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 4, 0, 0, 0, 0, location)

	portions, grams := countScheduledPortions(schedules, start, end, location)

	if portions != 2 || grams != 20 {
		t.Fatalf("expected only the two feedings before deletion, got %d portions and %v grams", portions, grams)
	}
}

func TestConsumptionIntervalIsAttributedToStartDate(t *testing.T) {
	location := time.FixedZone("COT", -5*60*60)
	start := time.Date(2026, 12, 2, 14, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 14, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, start, 52, location)

	if len(attributed) != 1 || attributed["2026-12-02"] != 52 {
		t.Fatalf("expected the full interval on the starting date, got %#v", attributed)
	}
	if _, exists := attributed["2026-12-03"]; exists {
		t.Fatalf("consumption was split or moved to the ending date: %#v", attributed)
	}
}

func TestLongMeasurementGapIsProratedAcrossLocalDays(t *testing.T) {
	location := time.FixedZone("COT", -5*60*60)
	start := time.Date(2026, 12, 14, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 17, 12, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, start, 144, location)

	want := map[string]float64{
		"2026-12-14": 24,
		"2026-12-15": 48,
		"2026-12-16": 48,
		"2026-12-17": 24,
	}
	if len(attributed) != len(want) {
		t.Fatalf("expected %d local dates, got %#v", len(want), attributed)
	}
	for date, grams := range want {
		if attributed[date] != grams {
			t.Fatalf("expected %v grams on %s, got %#v", grams, date, attributed)
		}
	}
}

func TestLongGapWithLateFirstFoodIsStillProrated(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 4, 12, 0, 0, 0, location)
	firstFood := time.Date(2026, 12, 3, 12, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, firstFood, 96, location)

	if len(attributed) != 2 || attributed["2026-12-03"] != 48 || attributed["2026-12-04"] != 48 {
		t.Fatalf("expected the long measurement gap to be prorated across the food-availability window, got %#v", attributed)
	}
}

func TestFortyEightHourGapStaysOnStartDate(t *testing.T) {
	location := time.FixedZone("COT", -5*60*60)
	start := time.Date(2026, 12, 14, 12, 0, 0, 0, location)
	end := start.Add(48 * time.Hour)

	attributed := attributeConsumption(start, end, start, 96, location)

	if len(attributed) != 1 || attributed["2026-12-14"] != 96 {
		t.Fatalf("expected the 48-hour interval to stay on the starting date, got %#v", attributed)
	}
}

func TestLongGapSkipsNonexistentLocalDate(t *testing.T) {
	location, err := time.LoadLocation("Pacific/Apia")
	if err != nil {
		t.Skipf("timezone database unavailable: %v", err)
	}
	start := time.Date(2011, 12, 29, 6, 0, 0, 0, location)
	end := time.Date(2012, 1, 1, 18, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, start, 120, location)

	if len(attributed) != 3 || attributed["2011-12-29"] != 36 || attributed["2011-12-31"] != 48 || attributed["2012-01-01"] != 36 {
		t.Fatalf("expected consumption only on existing local dates, got %#v", attributed)
	}
	if _, exists := attributed["2011-12-30"]; exists {
		t.Fatalf("consumption was assigned to a nonexistent local date: %#v", attributed)
	}
}

func TestLongGapUsesDateTransitionWhenMidnightIsSkipped(t *testing.T) {
	location, err := time.LoadLocation("America/Santiago")
	if err != nil {
		t.Skipf("timezone database unavailable: %v", err)
	}
	start := time.Date(2016, 8, 13, 12, 0, 0, 0, location)
	end := time.Date(2016, 8, 16, 12, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, start, 142, location)

	want := map[string]float64{
		"2016-08-13": 24,
		"2016-08-14": 46,
		"2016-08-15": 48,
		"2016-08-16": 24,
	}
	if len(attributed) != len(want) {
		t.Fatalf("expected %d local dates, got %#v", len(want), attributed)
	}
	for date, grams := range want {
		if attributed[date] != grams {
			t.Fatalf("expected %v grams on %s, got %#v", grams, date, attributed)
		}
	}
}

func TestZeroConsumptionKeepsMeasuredDay(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, start, 0, location)

	if len(attributed) != 1 || attributed["2026-12-01"] != 0 {
		t.Fatalf("expected zero consumption on the measured start date, got %#v", attributed)
	}
}

func TestEmptyBowlConsumptionStartsAtFirstFoodDate(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, location)
	firstFood := time.Date(2026, 12, 2, 8, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, firstFood, 20, location)

	if len(attributed) != 1 || attributed["2026-12-02"] != 20 {
		t.Fatalf("expected consumption on the first date food existed, got %#v", attributed)
	}
}

func TestConsumptionAtFirstFoodBoundaryStaysUnknown(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 8, 0, 0, 0, location)

	attributed := attributeConsumption(start, end, end, 10, location)

	if len(attributed) != 0 {
		t.Fatalf("expected no consumption before food was available, got %#v", attributed)
	}
}

func TestScheduledPortionsAcrossSkippedLocalDay(t *testing.T) {
	location, err := time.LoadLocation("Pacific/Apia")
	if err != nil {
		t.Skipf("timezone database unavailable: %v", err)
	}
	start := time.Date(2011, 12, 29, 6, 0, 0, 0, location)
	end := time.Date(2011, 12, 31, 18, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true}

	portions, grams := countScheduledPortions([]FeedingScheduleVersion{schedule}, start, end, location)

	if portions != 2 || grams != 20 {
		t.Fatalf("expected valid feeding events before and after skipped day, got %d portions and %v grams", portions, grams)
	}
}

func TestFirstFoodIgnoresFullyMissedScheduledPortion(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "missed",
	}

	found := firstPortionEventTime([]FeedingScheduleVersion{schedule}, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected first available food at %v, got %v", want, found)
	}
}

func TestFirstFoodKeepsPartiallyMissedScheduledPortion(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 2, PortionWeightG: 10, Active: true}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "missed",
	}

	found := firstPortionEventTime([]FeedingScheduleVersion{schedule}, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected partial dispensing at %v, got %v", want, found)
	}
}

func TestFirstFoodCountsSimultaneousSchedulesOnce(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedules := []FeedingScheduleVersion{
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true},
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true},
	}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "missed",
	}

	found := firstPortionEventTime(schedules, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected remaining simultaneous food at %v, got %v", want, found)
	}
}

func TestFirstFoodIgnoresDecimalMissedPortionRounding(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedules := []FeedingScheduleVersion{
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 0.1, Active: true},
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 0.2, Active: true},
	}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 0.3,
		Source:         "missed",
	}

	found := firstPortionEventTime(schedules, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected the next uncorrected decimal dispensing at %v, got %v", want, found)
	}
}

func TestFirstFoodNegativeAdjustmentCancelsEarlierPortion(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true}
	correction := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 12, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "adjustment",
	}

	found := firstPortionEventTime([]FeedingScheduleVersion{schedule}, []PortionEvent{correction}, start, end, location)

	want := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected the next uncorrected feeding at %v, got %v", want, found)
	}
}

func TestMissedFeederDoesNotCancelManualFoodAtSameMinute(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	feedingAt := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true}
	manual := PortionEvent{OccurredAt: feedingAt, Portions: 1, PortionWeightG: 10, Source: "manual"}
	missed := PortionEvent{OccurredAt: feedingAt, Portions: -1, PortionWeightG: 10, Source: "missed"}

	found := firstPortionEventTime([]FeedingScheduleVersion{schedule}, []PortionEvent{manual, missed}, start, end, location)

	if found == nil || !found.Equal(feedingAt) {
		t.Fatalf("expected manual food at %v to remain available, got %v", feedingAt, found)
	}
}

func TestFirstFoodAppliesMissedCorrectionAtIntervalStart(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedule := FeedingScheduleVersion{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10, Active: true}
	missed := PortionEvent{OccurredAt: start, Portions: -1, PortionWeightG: 10, Source: "missed"}

	found := firstPortionEventTime([]FeedingScheduleVersion{schedule}, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected the next uncorrected feeding at %v, got %v", want, found)
	}
}

func TestAdjustmentAtIntervalStartDoesNotCancelLaterRefillInSameMinute(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	end := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	correction := PortionEvent{OccurredAt: start, Portions: -1, PortionWeightG: 10, Source: "adjustment"}
	refillAt := start.Add(30 * time.Second)
	refill := PortionEvent{OccurredAt: refillAt, Portions: 1, PortionWeightG: 10, Source: "refill"}

	found := firstPortionEventTime(nil, []PortionEvent{correction, refill}, start, end, location)

	if found == nil || !found.Equal(refillAt) {
		t.Fatalf("expected the later refill at %v to remain available, got %v", refillAt, found)
	}
}
