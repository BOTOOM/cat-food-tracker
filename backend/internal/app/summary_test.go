package app

import (
	"math"
	"testing"
	"time"
)

func TestCountScheduledPortions(t *testing.T) {
	location := time.FixedZone("COT", -5*60*60)
	schedules := []FeedingSchedule{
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
	schedules := []FeedingSchedule{{TimeOfDay: "07:00", Portions: 1, PortionWeightG: 10, Active: true}}
	start := time.Date(2026, 12, 2, 7, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 7, 0, 0, 0, location)

	portions, _ := countScheduledPortions(schedules, start, end, location)
	if portions != 1 {
		t.Fatalf("expected only the ending boundary event, got %d", portions)
	}
}

func TestDistributeConsumptionAcrossSkippedLocalDay(t *testing.T) {
	location, err := time.LoadLocation("Pacific/Apia")
	if err != nil {
		t.Skipf("timezone database unavailable: %v", err)
	}
	start := time.Date(2011, 12, 29, 12, 0, 0, 0, location)
	end := time.Date(2011, 12, 31, 12, 0, 0, 0, location)

	distributed := distributeConsumption(start, end, start, 48, location)

	total := 0.0
	for _, value := range distributed {
		total += value
	}
	if math.Abs(total-48) > 0.0001 {
		t.Fatalf("expected distributed total 48, got %v in %#v", total, distributed)
	}
	if _, exists := distributed["2011-12-30"]; exists {
		t.Fatalf("skipped local day received consumption: %#v", distributed)
	}
}

func TestConsumptionAfterEmptyBowlStartsAtFirstFood(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, location)
	firstFood := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	events := []PortionEvent{{OccurredAt: firstFood, Portions: 1, PortionWeightG: 10}}

	found := firstPortionEventTime(nil, events, start, end, location)
	if found == nil || !found.Equal(firstFood) {
		t.Fatalf("expected first food at %v, got %v", firstFood, found)
	}
	distributed := distributeConsumption(start, end, *found, 20, location)
	if _, exists := distributed["2026-12-01"]; exists {
		t.Fatalf("consumption was assigned before food existed: %#v", distributed)
	}
	if distributed["2026-12-02"] <= 0 || distributed["2026-12-03"] <= 0 {
		t.Fatalf("expected consumption only after first food: %#v", distributed)
	}
}

func TestScheduledPortionsAcrossSkippedLocalDay(t *testing.T) {
	location, err := time.LoadLocation("Pacific/Apia")
	if err != nil {
		t.Skipf("timezone database unavailable: %v", err)
	}
	start := time.Date(2011, 12, 29, 6, 0, 0, 0, location)
	end := time.Date(2011, 12, 31, 18, 0, 0, 0, location)
	schedule := FeedingSchedule{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10}

	portions, grams := countScheduledPortions([]FeedingSchedule{schedule}, start, end, location)

	if portions != 2 || grams != 20 {
		t.Fatalf("expected valid feeding events before and after skipped day, got %d portions and %v grams", portions, grams)
	}
}

func TestDistributeConsumptionCrossingMidnight(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 23, 55, 0, 0, location)
	end := time.Date(2026, 12, 2, 0, 25, 0, 0, location)

	distributed := distributeConsumption(start, end, start, 30, location)

	if math.Abs(distributed["2026-12-01"]-5) > 0.0001 || math.Abs(distributed["2026-12-02"]-25) > 0.0001 {
		t.Fatalf("expected 5g before midnight and 25g after, got %#v", distributed)
	}
}

func TestDistributeZeroConsumptionKeepsMeasuredDays(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)

	distributed := distributeConsumption(start, end, start, 0, location)

	if len(distributed) != 2 {
		t.Fatalf("expected zero-consumption entries on both measured days, got %#v", distributed)
	}
	if distributed["2026-12-01"] != 0 || distributed["2026-12-02"] != 0 {
		t.Fatalf("expected zero consumption values, got %#v", distributed)
	}
}

func TestDistributeNegativeConsumptionStaysUnknown(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 12, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)

	distributed := distributeConsumption(start, end, start, -5, location)

	if len(distributed) != 0 {
		t.Fatalf("expected anomalous negative consumption to have no daily values, got %#v", distributed)
	}
}

func TestFirstFoodIgnoresFullyMissedScheduledPortion(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 3, 12, 0, 0, 0, location)
	schedule := FeedingSchedule{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "missed",
	}

	found := firstPortionEventTime([]FeedingSchedule{schedule}, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 2, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected first available food at %v, got %v", want, found)
	}
}

func TestFirstFoodKeepsPartiallyMissedScheduledPortion(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedule := FeedingSchedule{TimeOfDay: "08:00", Portions: 2, PortionWeightG: 10}
	missed := PortionEvent{
		OccurredAt:     time.Date(2026, 12, 1, 8, 0, 0, 0, location),
		Portions:       -1,
		PortionWeightG: 10,
		Source:         "missed",
	}

	found := firstPortionEventTime([]FeedingSchedule{schedule}, []PortionEvent{missed}, start, end, location)

	want := time.Date(2026, 12, 1, 8, 0, 0, 0, location)
	if found == nil || !found.Equal(want) {
		t.Fatalf("expected partial dispensing at %v, got %v", want, found)
	}
}

func TestFirstFoodCountsSimultaneousSchedulesOnce(t *testing.T) {
	location := time.UTC
	start := time.Date(2026, 12, 1, 0, 0, 0, 0, location)
	end := time.Date(2026, 12, 2, 12, 0, 0, 0, location)
	schedules := []FeedingSchedule{
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10},
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 10},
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
	schedules := []FeedingSchedule{
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 0.1},
		{TimeOfDay: "08:00", Portions: 1, PortionWeightG: 0.2},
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
