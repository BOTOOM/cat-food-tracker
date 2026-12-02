package app

import (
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
