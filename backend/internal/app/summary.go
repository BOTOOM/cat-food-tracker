package app

import (
	"errors"
	"net/http"
	"sort"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5"
)

func (s *Server) handleCatSummary(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	days := 30
	if raw := r.URL.Query().Get("days"); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > 365 {
			writeError(w, http.StatusBadRequest, "days must be between 1 and 365")
			return
		}
		days = parsed
	}
	to := time.Now()
	from := to.AddDate(0, 0, -days)

	measurements, err := s.measurementsBetween(r, catID, from, to)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	schedules, err := s.activeSchedules(r, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	manualEvents, err := s.portionEventsBetween(r, catID, from, to)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}

	intervals := make([]ConsumptionInterval, 0)
	dailyByDate := make(map[string]*DailyConsumption)
	positiveConsumption := 0.0
	coverageDays := 0.0

	for i := 0; i+1 < len(measurements); i++ {
		start := measurements[i]
		end := measurements[i+1]
		scheduledByDate := scheduledPortionsByDate(schedules, start.MeasuredAt, end.MeasuredAt, s.location)
		scheduledPortions, scheduledGrams := sumPortionTotals(scheduledByDate)
		manualByDate := make(map[string]portionTotals)
		manualPortions := 0
		manualGrams := 0.0
		for _, event := range manualEvents {
			if event.OccurredAt.After(start.MeasuredAt) && !event.OccurredAt.After(end.MeasuredAt) {
				dateKey := event.OccurredAt.In(s.location).Format("2006-01-02")
				item := manualByDate[dateKey]
				item.portions += event.Portions
				item.grams += float64(event.Portions) * event.PortionWeightG
				manualByDate[dateKey] = item
				manualPortions += event.Portions
				manualGrams += float64(event.Portions) * event.PortionWeightG
			}
		}
		dispensed := scheduledGrams + manualGrams
		consumed := start.FoodWeightG + dispensed - end.FoodWeightG
		hours := end.MeasuredAt.Sub(start.MeasuredAt).Hours()
		interval := ConsumptionInterval{
			StartMeasuredAt:   start.MeasuredAt,
			EndMeasuredAt:     end.MeasuredAt,
			StartFoodWeightG:  start.FoodWeightG,
			EndFoodWeightG:    end.FoodWeightG,
			ScheduledPortions: scheduledPortions,
			ManualPortions:    manualPortions,
			DispensedG:        round2(dispensed),
			ConsumedG:         round2(consumed),
			Hours:             round2(hours),
			Anomalous:         consumed < 0,
		}
		intervals = append(intervals, interval)
		if consumed >= 0 && hours > 0 {
			positiveConsumption += consumed
			coverageDays += hours / 24
		}
		if hours > 0 {
			visibleConsumed := consumed
			if visibleConsumed < 0 {
				visibleConsumed = 0
			}
			cursor := start.MeasuredAt.In(s.location)
			endLocal := end.MeasuredAt.In(s.location)
			for cursor.Before(endLocal) {
				nextDay := time.Date(cursor.Year(), cursor.Month(), cursor.Day(), 0, 0, 0, 0, s.location).AddDate(0, 0, 1)
				segmentEnd := nextDay
				if endLocal.Before(nextDay) {
					segmentEnd = endLocal
				}
				fraction := segmentEnd.Sub(cursor).Hours() / hours
				dateKey := cursor.Format("2006-01-02")
				daily := dailyByDate[dateKey]
				if daily == nil {
					daily = &DailyConsumption{Date: dateKey}
					dailyByDate[dateKey] = daily
				}
				daily.ConsumedG += visibleConsumed * fraction
				daily.Measurements++
				cursor = segmentEnd
			}
		}
		for dateKey, item := range scheduledByDate {
			daily := dailyByDate[dateKey]
			if daily == nil {
				daily = &DailyConsumption{Date: dateKey}
				dailyByDate[dateKey] = daily
			}
			daily.DispensedG += item.grams
			daily.Portions += item.portions
		}
		for dateKey, item := range manualByDate {
			daily := dailyByDate[dateKey]
			if daily == nil {
				daily = &DailyConsumption{Date: dateKey}
				dailyByDate[dateKey] = daily
			}
			daily.DispensedG += item.grams
			daily.Portions += item.portions
		}
	}

	// A short measurement gap (for example one hour after feeding) is not a
	// representative full day. Only estimate daily consumption once the valid
	// intervals cover at least most of a day.
	hasDailyEstimate := coverageDays >= 0.8
	averageDailyConsumption := 0.0
	if hasDailyEstimate {
		averageDailyConsumption = positiveConsumption / coverageDays
	}
	scheduledPortionsPerDay := 0
	scheduledGramsPerDay := 0.0
	for _, schedule := range schedules {
		scheduledPortionsPerDay += schedule.Portions
		scheduledGramsPerDay += float64(schedule.Portions) * schedule.PortionWeightG
	}

	daily := make([]DailyConsumption, 0, len(dailyByDate))
	for _, item := range dailyByDate {
		item.ConsumedG = round2(item.ConsumedG)
		item.DispensedG = round2(item.DispensedG)
		daily = append(daily, *item)
	}
	sort.Slice(daily, func(i, j int) bool { return daily[i].Date < daily[j].Date })

	latest, err := s.latestBowlMeasurement(r, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	var projection *float64
	if latest != nil && hasDailyEstimate {
		projected := latest.FoodWeightG + scheduledGramsPerDay - averageDailyConsumption
		projected = round2(projected)
		projection = &projected
	}

	writeJSON(w, http.StatusOK, CatSummary{
		CatID:                        catID,
		From:                         from,
		To:                           to,
		LatestMeasurement:            latest,
		ScheduledPortionsPerDay:      scheduledPortionsPerDay,
		ScheduledGramsPerDay:         round2(scheduledGramsPerDay),
		AverageDailyConsumptionG:     round2(averageDailyConsumption),
		CoverageHours:                round2(coverageDays * 24),
		ProjectedFoodWeightTomorrowG: projection,
		Intervals:                    intervals,
		Daily:                        daily,
	})
}

func (s *Server) measurementsBetween(r *http.Request, catID int64, from, to time.Time) ([]BowlMeasurement, error) {
	rows, err := s.db.Query(r.Context(), bowlMeasurementSelect+` WHERE cat_id = $1 AND measured_at >= $2 AND measured_at <= $3 ORDER BY measured_at ASC`, catID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	measurements := make([]BowlMeasurement, 0)
	for rows.Next() {
		var measurement BowlMeasurement
		if err := rows.Scan(&measurement.ID, &measurement.CatID, &measurement.MeasuredAt, &measurement.TotalWeightG, &measurement.EmptyBowlWeightG, &measurement.FoodWeightG, &measurement.Notes, &measurement.CreatedAt); err != nil {
			return nil, err
		}
		measurements = append(measurements, measurement)
	}
	return measurements, rows.Err()
}

func (s *Server) activeSchedules(r *http.Request, catID int64) ([]FeedingSchedule, error) {
	rows, err := s.db.Query(r.Context(), scheduleSelect+` WHERE cat_id = $1 AND active = TRUE ORDER BY time_of_day`, catID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	schedules := make([]FeedingSchedule, 0)
	for rows.Next() {
		var schedule FeedingSchedule
		if err := rows.Scan(&schedule.ID, &schedule.CatID, &schedule.TimeOfDay, &schedule.Portions, &schedule.PortionWeightG, &schedule.Active, &schedule.CreatedAt, &schedule.UpdatedAt); err != nil {
			return nil, err
		}
		schedules = append(schedules, schedule)
	}
	return schedules, rows.Err()
}

func (s *Server) portionEventsBetween(r *http.Request, catID int64, from, to time.Time) ([]PortionEvent, error) {
	rows, err := s.db.Query(r.Context(), portionEventSelect+` WHERE cat_id = $1 AND occurred_at >= $2 AND occurred_at <= $3 ORDER BY occurred_at ASC`, catID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	events := make([]PortionEvent, 0)
	for rows.Next() {
		var event PortionEvent
		if err := rows.Scan(&event.ID, &event.CatID, &event.OccurredAt, &event.Portions, &event.PortionWeightG, &event.Source, &event.Notes, &event.CreatedAt); err != nil {
			return nil, err
		}
		events = append(events, event)
	}
	return events, rows.Err()
}

type portionTotals struct {
	portions int
	grams    float64
}

func (s *Server) latestBowlMeasurement(r *http.Request, catID int64) (*BowlMeasurement, error) {
	measurement, err := scanBowlMeasurement(s.db.QueryRow(r.Context(), bowlMeasurementSelect+` WHERE cat_id = $1 ORDER BY measured_at DESC LIMIT 1`, catID))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &measurement, nil
}

func countScheduledPortions(schedules []FeedingSchedule, start, end time.Time, location *time.Location) (int, float64) {
	return sumPortionTotals(scheduledPortionsByDate(schedules, start, end, location))
}

func sumPortionTotals(byDate map[string]portionTotals) (int, float64) {
	portions := 0
	grams := 0.0
	for _, item := range byDate {
		portions += item.portions
		grams += item.grams
	}
	return portions, grams
}

func scheduledPortionsByDate(schedules []FeedingSchedule, start, end time.Time, location *time.Location) map[string]portionTotals {
	byDate := make(map[string]portionTotals)
	startLocal := start.In(location)
	endLocal := end.In(location)
	day := time.Date(startLocal.Year(), startLocal.Month(), startLocal.Day(), 0, 0, 0, 0, location)
	lastDay := time.Date(endLocal.Year(), endLocal.Month(), endLocal.Day(), 0, 0, 0, 0, location)
	for !day.After(lastDay) {
		for _, schedule := range schedules {
			normalized, err := normalizeTimeOfDay(schedule.TimeOfDay)
			if err != nil {
				continue
			}
			parsed, _ := time.Parse("15:04", normalized)
			eventAt := time.Date(day.Year(), day.Month(), day.Day(), parsed.Hour(), parsed.Minute(), 0, 0, location)
			if eventAt.After(start) && !eventAt.After(end) {
				dateKey := eventAt.Format("2006-01-02")
				item := byDate[dateKey]
				item.portions += schedule.Portions
				item.grams += float64(schedule.Portions) * schedule.PortionWeightG
				byDate[dateKey] = item
			}
		}
		day = day.AddDate(0, 0, 1)
	}
	return byDate
}

func round2(value float64) float64 {
	if value >= 0 {
		return float64(int(value*100+0.5)) / 100
	}
	return float64(int(value*100-0.5)) / 100
}
