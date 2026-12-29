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
	currentSchedules, err := s.activeSchedules(r, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	scheduleVersions, err := s.scheduleVersionsBetween(r, catID, from, to)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	manualEvents, err := s.portionEventsBetween(r, catID, from, to)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	wetByDate, err := s.wetFoodConsumptionByDate(r, catID, from, to)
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
		scheduledByDate := scheduledPortionsByDate(scheduleVersions, start.MeasuredAt, end.MeasuredAt, s.location)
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
			// Normal daily readings answer "how much was eaten in the last day?"
			// and stay assigned to the day they started. Gaps over 48 hours are
			// prorated across the local dates they actually cover.
			attributionStart := start.MeasuredAt
			includeConsumption := true
			if start.FoodWeightG <= 0 && consumed > 0 {
				if firstFood := firstPortionEventTime(scheduleVersions, manualEvents, start.MeasuredAt, end.MeasuredAt, s.location); firstFood != nil {
					attributionStart = *firstFood
				} else {
					includeConsumption = false
				}
			}
			if includeConsumption {
				estimated := consumed > 0 && end.MeasuredAt.Sub(start.MeasuredAt).Hours() > 48
				for dateKey, consumedOnDate := range attributeConsumption(start.MeasuredAt, end.MeasuredAt, attributionStart, consumed, s.location) {
					daily := dailyByDate[dateKey]
					if daily == nil {
						daily = &DailyConsumption{Date: dateKey}
						dailyByDate[dateKey] = daily
					}
					daily.ConsumedG += consumedOnDate
					daily.Measurements++
					daily.Estimated = daily.Estimated || estimated
				}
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
	for dateKey, grams := range wetByDate {
		daily := dailyByDate[dateKey]
		if daily == nil {
			daily = &DailyConsumption{Date: dateKey}
			dailyByDate[dateKey] = daily
		}
		daily.WetConsumedG += grams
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
	for _, schedule := range currentSchedules {
		scheduledPortionsPerDay += schedule.Portions
		scheduledGramsPerDay += float64(schedule.Portions) * schedule.PortionWeightG
	}

	daily := make([]DailyConsumption, 0, len(dailyByDate))
	for _, item := range dailyByDate {
		item.ConsumedG = round2(item.ConsumedG)
		item.WetConsumedG = round2(item.WetConsumedG)
		item.TotalConsumedG = round2(item.ConsumedG + item.WetConsumedG)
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
	measurement, err := scanBowlMeasurement(s.db.QueryRow(r.Context(), bowlMeasurementSelect+` WHERE cat_id = $1 AND measured_at <= $2 ORDER BY measured_at DESC LIMIT 1`, catID, time.Now()))
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &measurement, nil
}

func scheduleVersionApplies(schedule FeedingScheduleVersion, instant time.Time) bool {
	return schedule.Active && !schedule.EffectiveFrom.After(instant) && (schedule.EffectiveTo == nil || instant.Before(*schedule.EffectiveTo))
}

func (s *Server) scheduleVersionsBetween(r *http.Request, catID int64, from, to time.Time) ([]FeedingScheduleVersion, error) {
	rows, err := s.db.Query(r.Context(), `
		SELECT id, schedule_id, cat_id, time_of_day::text, portions, portion_weight_g, active, effective_from, effective_to, created_at
		FROM feeding_schedule_versions
		WHERE cat_id = $1 AND effective_from <= $3 AND (effective_to IS NULL OR effective_to > $2)
		ORDER BY effective_from ASC
	`, catID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	versions := make([]FeedingScheduleVersion, 0)
	for rows.Next() {
		var version FeedingScheduleVersion
		if err := rows.Scan(&version.ID, &version.ScheduleID, &version.CatID, &version.TimeOfDay, &version.Portions, &version.PortionWeightG, &version.Active, &version.EffectiveFrom, &version.EffectiveTo, &version.CreatedAt); err != nil {
			return nil, err
		}
		versions = append(versions, version)
	}
	return versions, rows.Err()
}

func countScheduledPortions(schedules []FeedingScheduleVersion, start, end time.Time, location *time.Location) (int, float64) {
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

func scheduledPortionsByDate(schedules []FeedingScheduleVersion, start, end time.Time, location *time.Location) map[string]portionTotals {
	byDate := make(map[string]portionTotals)
	forEachLocalDate(start, end, location, func(year int, month time.Month, day int) {
		for _, schedule := range schedules {
			normalized, err := normalizeTimeOfDay(schedule.TimeOfDay)
			if err != nil {
				continue
			}
			parsed, _ := time.Parse("15:04", normalized)
			eventAt := time.Date(year, month, day, parsed.Hour(), parsed.Minute(), 0, 0, location)
			if !scheduleVersionApplies(schedule, eventAt) {
				continue
			}
			eventYear, eventMonth, eventDay := eventAt.Date()
			if eventYear != year || eventMonth != month || eventDay != day {
				continue
			}
			if eventAt.After(start) && !eventAt.After(end) {
				dateKey := eventAt.Format("2006-01-02")
				item := byDate[dateKey]
				item.portions += schedule.Portions
				item.grams += float64(schedule.Portions) * schedule.PortionWeightG
				byDate[dateKey] = item
			}
		}
	})
	return byDate
}

func attributeConsumption(start, end, availabilityStart time.Time, consumed float64, location *time.Location) map[string]float64 {
	result := make(map[string]float64)
	if consumed < 0 || !end.After(start) {
		return result
	}
	if availabilityStart.Before(start) {
		availabilityStart = start
	}
	if !end.After(availabilityStart) {
		return result
	}
	measurementHours := end.Sub(start).Hours()
	availabilityHours := end.Sub(availabilityStart).Hours()
	if measurementHours <= 48 {
		result[availabilityStart.In(location).Format("2006-01-02")] = consumed
		return result
	}

	cursor := availabilityStart.In(location)
	localEnd := end.In(location)
	for cursor.Before(localEnd) {
		next := nextLocalDateStart(cursor, location)
		if !next.After(cursor) {
			next = localEnd
		}
		if next.After(localEnd) {
			next = localEnd
		}
		hoursInDay := next.Sub(cursor).Hours()
		if hoursInDay > 0 {
			result[cursor.Format("2006-01-02")] += consumed * hoursInDay / availabilityHours
		}
		cursor = next
	}
	return result
}

func nextLocalDateStart(after time.Time, location *time.Location) time.Time {
	after = after.In(location)
	year, month, day := after.Date()
	probe := after.Truncate(time.Hour)
	for range 72 {
		probe = probe.Add(time.Hour)
		probeYear, probeMonth, probeDay := probe.In(location).Date()
		if probeYear == year && probeMonth == month && probeDay == day {
			continue
		}

		low := probe.Add(-time.Hour)
		high := probe
		for range 60 {
			mid := low.Add(high.Sub(low) / 2)
			midYear, midMonth, midDay := mid.In(location).Date()
			if midYear == year && midMonth == month && midDay == day {
				low = mid
			} else {
				high = mid
			}
		}
		return high
	}
	return after.Add(24 * time.Hour)
}

type foodOccurrence struct {
	at        time.Time
	grams     float64
	scheduled bool
}

func subtractFoodAtMinute(occurrences []foodOccurrence, at time.Time, grams float64, scheduledOnly bool) float64 {
	minute := at.Truncate(time.Minute)
	for i := range occurrences {
		if grams <= 0.000001 {
			break
		}
		if occurrences[i].at.After(at) || !occurrences[i].at.Truncate(time.Minute).Equal(minute) || occurrences[i].grams <= 0.000001 {
			continue
		}
		if scheduledOnly && !occurrences[i].scheduled {
			continue
		}
		deducted := occurrences[i].grams
		if deducted > grams {
			deducted = grams
		}
		occurrences[i].grams -= deducted
		grams -= deducted
	}
	return grams
}

func firstPortionEventTime(schedules []FeedingScheduleVersion, manualEvents []PortionEvent, start, end time.Time, location *time.Location) *time.Time {
	occurrences := make([]foodOccurrence, 0)
	inInterval := func(candidate time.Time) bool {
		return !candidate.Before(start) && !candidate.After(end)
	}
	for _, event := range manualEvents {
		if event.Portions > 0 && event.PortionWeightG > 0 && inInterval(event.OccurredAt) {
			occurrences = append(occurrences, foodOccurrence{
				at:    event.OccurredAt,
				grams: float64(event.Portions) * event.PortionWeightG,
			})
		}
	}
	forEachLocalDate(start, end, location, func(year int, month time.Month, day int) {
		for _, schedule := range schedules {
			if schedule.Portions <= 0 || schedule.PortionWeightG <= 0 {
				continue
			}
			normalized, err := normalizeTimeOfDay(schedule.TimeOfDay)
			if err != nil {
				continue
			}
			parsed, _ := time.Parse("15:04", normalized)
			eventAt := time.Date(year, month, day, parsed.Hour(), parsed.Minute(), 0, 0, location)
			if !scheduleVersionApplies(schedule, eventAt) || !inInterval(eventAt) {
				continue
			}
			eventYear, eventMonth, eventDay := eventAt.Date()
			if eventYear == year && eventMonth == month && eventDay == day {
				occurrences = append(occurrences, foodOccurrence{
					at:        eventAt,
					grams:     float64(schedule.Portions) * schedule.PortionWeightG,
					scheduled: true,
				})
			}
		}
	})
	sort.Slice(occurrences, func(i, j int) bool { return occurrences[i].at.Before(occurrences[j].at) })

	corrections := make([]PortionEvent, 0)
	for _, event := range manualEvents {
		if event.Portions < 0 && event.PortionWeightG > 0 && !event.OccurredAt.Before(start) && !event.OccurredAt.After(end) {
			corrections = append(corrections, event)
		}
	}
	sort.Slice(corrections, func(i, j int) bool { return corrections[i].OccurredAt.Before(corrections[j].OccurredAt) })
	for _, correction := range corrections {
		remaining := float64(-correction.Portions) * correction.PortionWeightG
		missed := correction.Source == "missed"
		remaining = subtractFoodAtMinute(occurrences, correction.OccurredAt, remaining, missed)
		if missed {
			continue
		}
		for i := len(occurrences) - 1; i >= 0 && remaining > 0.000001; i-- {
			if occurrences[i].at.After(correction.OccurredAt) || occurrences[i].grams <= 0.000001 {
				continue
			}
			deducted := occurrences[i].grams
			if deducted > remaining {
				deducted = remaining
			}
			occurrences[i].grams -= deducted
			remaining -= deducted
		}
	}

	var first *time.Time
	for _, occurrence := range occurrences {
		if occurrence.grams <= 0.000001 {
			continue
		}
		if first == nil || occurrence.at.Before(*first) {
			copy := occurrence.at
			first = &copy
		}
	}
	return first
}

func forEachLocalDate(start, end time.Time, location *time.Location, visit func(year int, month time.Month, day int)) {
	startLocal := start.In(location)
	endLocal := end.In(location)
	startYear, startMonth, startDay := startLocal.Date()
	endYear, endMonth, endDay := endLocal.Date()
	cursor := time.Date(startYear, startMonth, startDay, 0, 0, 0, 0, time.UTC)
	last := time.Date(endYear, endMonth, endDay, 0, 0, 0, 0, time.UTC)
	for !cursor.After(last) {
		year, month, day := cursor.Date()
		visit(year, month, day)
		cursor = cursor.AddDate(0, 0, 1)
	}
}

func round2(value float64) float64 {
	if value >= 0 {
		return float64(int(value*100+0.5)) / 100
	}
	return float64(int(value*100-0.5)) / 100
}
