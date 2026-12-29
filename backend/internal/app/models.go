package app

import "time"

type Cat struct {
	ID              int64      `json:"id"`
	Name            string     `json:"name"`
	Sex             string     `json:"sex"`
	Breed           string     `json:"breed"`
	Color           string     `json:"color"`
	Microchip       string     `json:"microchip"`
	BirthDate       *time.Time `json:"birth_date,omitempty"`
	BowlWeightGrams float64    `json:"bowl_weight_g"`
	Notes           string     `json:"notes"`
	CreatedAt       time.Time  `json:"created_at"`
	ArchivedAt      *time.Time `json:"archived_at,omitempty"`
}

type CatInput struct {
	Name            string  `json:"name"`
	Sex             string  `json:"sex"`
	Breed           string  `json:"breed"`
	Color           string  `json:"color"`
	Microchip       string  `json:"microchip"`
	BirthDate       string  `json:"birth_date"`
	BowlWeightGrams float64 `json:"bowl_weight_g"`
	Notes           string  `json:"notes"`
}

type FeedingSchedule struct {
	ID             int64     `json:"id"`
	CatID          int64     `json:"cat_id"`
	TimeOfDay      string    `json:"time_of_day"`
	Portions       int       `json:"portions"`
	PortionWeightG float64   `json:"portion_weight_g"`
	Active         bool      `json:"active"`
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

type FeedingScheduleVersion struct {
	ID             int64      `json:"id"`
	ScheduleID     int64      `json:"schedule_id"`
	CatID          int64      `json:"cat_id"`
	TimeOfDay      string     `json:"time_of_day"`
	Portions       int        `json:"portions"`
	PortionWeightG float64    `json:"portion_weight_g"`
	Active         bool       `json:"active"`
	EffectiveFrom  time.Time  `json:"effective_from"`
	EffectiveTo    *time.Time `json:"effective_to"`
	CreatedAt      time.Time  `json:"created_at"`
}

type FeedingScheduleInput struct {
	TimeOfDay      string  `json:"time_of_day"`
	Portions       int     `json:"portions"`
	PortionWeightG float64 `json:"portion_weight_g"`
	Active         *bool   `json:"active"`
}

type PortionEvent struct {
	ID             int64     `json:"id"`
	CatID          int64     `json:"cat_id"`
	OccurredAt     time.Time `json:"occurred_at"`
	Portions       int       `json:"portions"`
	PortionWeightG float64   `json:"portion_weight_g"`
	Source         string    `json:"source"`
	Notes          string    `json:"notes"`
	CreatedAt      time.Time `json:"created_at"`
}

type PortionEventInput struct {
	OccurredAt     time.Time `json:"occurred_at"`
	Portions       int       `json:"portions"`
	PortionWeightG float64   `json:"portion_weight_g"`
	Source         string    `json:"source"`
	Notes          string    `json:"notes"`
}

type BowlMeasurement struct {
	ID               int64     `json:"id"`
	CatID            int64     `json:"cat_id"`
	MeasuredAt       time.Time `json:"measured_at"`
	TotalWeightG     float64   `json:"total_weight_g"`
	EmptyBowlWeightG float64   `json:"empty_bowl_weight_g"`
	FoodWeightG      float64   `json:"food_weight_g"`
	Notes            string    `json:"notes"`
	CreatedAt        time.Time `json:"created_at"`
}

type BowlMeasurementInput struct {
	MeasuredAt   time.Time `json:"measured_at"`
	TotalWeightG float64   `json:"total_weight_g"`
	Notes        string    `json:"notes"`
}

type CatWeight struct {
	ID         int64     `json:"id"`
	CatID      int64     `json:"cat_id"`
	MeasuredAt time.Time `json:"measured_at"`
	WeightG    float64   `json:"weight_g"`
	Notes      string    `json:"notes"`
	CreatedAt  time.Time `json:"created_at"`
}

type CatWeightInput struct {
	MeasuredAt time.Time `json:"measured_at"`
	WeightG    float64   `json:"weight_g"`
	Notes      string    `json:"notes"`
}

type HealthRecord struct {
	ID         int64      `json:"id"`
	CatID      int64      `json:"cat_id"`
	Category   string     `json:"category"`
	Name       string     `json:"name"`
	OccurredOn time.Time  `json:"occurred_on"`
	NextDueOn  *time.Time `json:"next_due_on,omitempty"`
	Dosage     string     `json:"dosage"`
	Frequency  string     `json:"frequency"`
	Notes      string     `json:"notes"`
	CreatedAt  time.Time  `json:"created_at"`
	UpdatedAt  time.Time  `json:"updated_at"`
}

type HealthRecordInput struct {
	Category   string `json:"category"`
	Name       string `json:"name"`
	OccurredOn string `json:"occurred_on"`
	NextDueOn  string `json:"next_due_on"`
	Dosage     string `json:"dosage"`
	Frequency  string `json:"frequency"`
	Notes      string `json:"notes"`
}

type Incident struct {
	ID         int64     `json:"id"`
	CatID      *int64    `json:"cat_id,omitempty"`
	OccurredAt time.Time `json:"occurred_at"`
	Type       string    `json:"type"`
	Title      string    `json:"title"`
	Notes      string    `json:"notes"`
	CreatedAt  time.Time `json:"created_at"`
}

type IncidentInput struct {
	CatID      *int64    `json:"cat_id"`
	OccurredAt time.Time `json:"occurred_at"`
	Type       string    `json:"type"`
	Title      string    `json:"title"`
	Notes      string    `json:"notes"`
}

type WetFoodDish struct {
	ID           int64     `json:"id"`
	Name         string    `json:"name"`
	EmptyWeightG float64   `json:"empty_weight_g"`
	Active       bool      `json:"active"`
	CreatedAt    time.Time `json:"created_at"`
	UpdatedAt    time.Time `json:"updated_at"`
}

type WetFoodDishInput struct {
	Name         string  `json:"name"`
	EmptyWeightG float64 `json:"empty_weight_g"`
}

type WetFoodEntry struct {
	ID             int64     `json:"id"`
	CatID          int64     `json:"cat_id"`
	DishID         int64     `json:"dish_id"`
	DishName       string    `json:"dish_name"`
	EmptyWeightG   float64   `json:"empty_weight_g"`
	MeasuredAt     time.Time `json:"measured_at"`
	TotalWeightG   float64   `json:"total_weight_g"`
	WetFoodWeightG float64   `json:"wet_food_weight_g"`
	Notes          string    `json:"notes"`
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

type WetFoodEntryInput struct {
	DishID       int64     `json:"dish_id"`
	MeasuredAt   time.Time `json:"measured_at"`
	TotalWeightG float64   `json:"total_weight_g"`
	Notes        string    `json:"notes"`
}

type ConsumptionInterval struct {
	StartMeasuredAt   time.Time `json:"start_measured_at"`
	EndMeasuredAt     time.Time `json:"end_measured_at"`
	StartFoodWeightG  float64   `json:"start_food_weight_g"`
	EndFoodWeightG    float64   `json:"end_food_weight_g"`
	ScheduledPortions int       `json:"scheduled_portions"`
	ManualPortions    int       `json:"manual_portions"`
	DispensedG        float64   `json:"dispensed_g"`
	ConsumedG         float64   `json:"consumed_g"`
	Hours             float64   `json:"hours"`
	Anomalous         bool      `json:"anomalous"`
}

type DailyConsumption struct {
	Date           string  `json:"date"`
	ConsumedG      float64 `json:"consumed_g"`
	WetConsumedG   float64 `json:"wet_consumed_g"`
	TotalConsumedG float64 `json:"total_consumed_g"`
	DispensedG     float64 `json:"dispensed_g"`
	Portions       int     `json:"portions"`
	Measurements   int     `json:"measurements"`
	Estimated      bool    `json:"estimated"`
}

type CatSummary struct {
	CatID                        int64                 `json:"cat_id"`
	From                         time.Time             `json:"from"`
	To                           time.Time             `json:"to"`
	LatestMeasurement            *BowlMeasurement      `json:"latest_measurement,omitempty"`
	ScheduledPortionsPerDay      int                   `json:"scheduled_portions_per_day"`
	ScheduledGramsPerDay         float64               `json:"scheduled_grams_per_day"`
	AverageDailyConsumptionG     float64               `json:"average_daily_consumption_g"`
	CoverageHours                float64               `json:"coverage_hours"`
	ProjectedFoodWeightTomorrowG *float64              `json:"projected_food_weight_tomorrow_g,omitempty"`
	Intervals                    []ConsumptionInterval `json:"intervals"`
	Daily                        []DailyConsumption    `json:"daily"`
}
