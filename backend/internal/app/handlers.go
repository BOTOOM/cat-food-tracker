package app

import (
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5"
)

const catSelect = `SELECT id, name, sex, breed, color, microchip, birth_date, bowl_weight_g, notes, created_at, archived_at FROM cats`

func scanCat(row pgx.Row) (Cat, error) {
	var cat Cat
	err := row.Scan(&cat.ID, &cat.Name, &cat.Sex, &cat.Breed, &cat.Color, &cat.Microchip, &cat.BirthDate, &cat.BowlWeightGrams, &cat.Notes, &cat.CreatedAt, &cat.ArchivedAt)
	return cat, err
}

func scanCats(rows pgx.Rows) ([]Cat, error) {
	defer rows.Close()
	cats := make([]Cat, 0)
	for rows.Next() {
		var cat Cat
		if err := rows.Scan(&cat.ID, &cat.Name, &cat.Sex, &cat.Breed, &cat.Color, &cat.Microchip, &cat.BirthDate, &cat.BowlWeightGrams, &cat.Notes, &cat.CreatedAt, &cat.ArchivedAt); err != nil {
			return nil, err
		}
		cats = append(cats, cat)
	}
	return cats, rows.Err()
}

func validateCatInput(input CatInput) error {
	if input.Name == "" {
		return errors.New("name is required")
	}
	if input.BowlWeightGrams < 0 {
		return errors.New("bowl_weight_g must be zero or greater")
	}
	if input.BirthDate != "" {
		if _, err := parseDate(input.BirthDate); err != nil {
			return errors.New("birth_date must use YYYY-MM-DD")
		}
	}
	return nil
}

func (s *Server) handleListCats(w http.ResponseWriter, r *http.Request) {
	rows, err := s.db.Query(r.Context(), catSelect+` WHERE archived_at IS NULL ORDER BY name`)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	cats, err := scanCats(rows)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, cats)
}

func (s *Server) handleCreateCat(w http.ResponseWriter, r *http.Request) {
	var input CatInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateCatInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	birthDate, _ := parseDate(input.BirthDate)
	cat, err := scanCat(s.db.QueryRow(r.Context(), `
		INSERT INTO cats (name, sex, breed, color, microchip, birth_date, bowl_weight_g, notes)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		RETURNING id, name, sex, breed, color, microchip, birth_date, bowl_weight_g, notes, created_at, archived_at
	`, input.Name, input.Sex, input.Breed, input.Color, input.Microchip, birthDate, input.BowlWeightGrams, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, cat)
}

func (s *Server) handleGetCat(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	cat, err := scanCat(s.db.QueryRow(r.Context(), catSelect+` WHERE id = $1`, id))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "cat not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, cat)
}

func (s *Server) handleUpdateCat(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input CatInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateCatInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	birthDate, _ := parseDate(input.BirthDate)
	cat, err := scanCat(s.db.QueryRow(r.Context(), `
		UPDATE cats SET name = $2, sex = $3, breed = $4, color = $5, microchip = $6, birth_date = $7, bowl_weight_g = $8, notes = $9
		WHERE id = $1
		RETURNING id, name, sex, breed, color, microchip, birth_date, bowl_weight_g, notes, created_at, archived_at
	`, id, input.Name, input.Sex, input.Breed, input.Color, input.Microchip, birthDate, input.BowlWeightGrams, input.Notes))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "cat not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, cat)
}

func (s *Server) handleArchiveCat(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	result, err := s.db.Exec(r.Context(), `UPDATE cats SET archived_at = now() WHERE id = $1 AND archived_at IS NULL`, id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if result.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "cat not found")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func normalizeTimeOfDay(value string) (string, error) {
	for _, layout := range []string{"15:04", "15:04:05"} {
		if parsed, err := time.Parse(layout, value); err == nil {
			return parsed.Format("15:04"), nil
		}
	}
	return "", errors.New("time_of_day must use HH:MM")
}

func validateScheduleInput(input FeedingScheduleInput) error {
	if _, err := normalizeTimeOfDay(input.TimeOfDay); err != nil {
		return err
	}
	if input.Portions <= 0 {
		return errors.New("portions must be greater than zero")
	}
	if input.PortionWeightG <= 0 {
		return errors.New("portion_weight_g must be greater than zero")
	}
	return nil
}

func scanSchedule(row pgx.Row) (FeedingSchedule, error) {
	var schedule FeedingSchedule
	err := row.Scan(&schedule.ID, &schedule.CatID, &schedule.TimeOfDay, &schedule.Portions, &schedule.PortionWeightG, &schedule.Active, &schedule.CreatedAt, &schedule.UpdatedAt)
	return schedule, err
}

const scheduleSelect = `SELECT id, cat_id, time_of_day::text, portions, portion_weight_g, active, created_at, updated_at FROM feeding_schedules`

func (s *Server) handleListFeedingSchedules(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), scheduleSelect+` WHERE cat_id = $1 ORDER BY time_of_day`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	schedules := make([]FeedingSchedule, 0)
	for rows.Next() {
		var schedule FeedingSchedule
		if err := rows.Scan(&schedule.ID, &schedule.CatID, &schedule.TimeOfDay, &schedule.Portions, &schedule.PortionWeightG, &schedule.Active, &schedule.CreatedAt, &schedule.UpdatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		schedules = append(schedules, schedule)
	}
	writeJSON(w, http.StatusOK, schedules)
}

func (s *Server) handleListFeedingScheduleVersions(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), `
		SELECT id, schedule_id, cat_id, time_of_day::text, portions, portion_weight_g, active, effective_from, effective_to, created_at
		FROM feeding_schedule_versions
		WHERE cat_id = $1
		ORDER BY effective_from DESC, id DESC
		LIMIT 500
	`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	versions := make([]FeedingScheduleVersion, 0)
	for rows.Next() {
		var version FeedingScheduleVersion
		if err := rows.Scan(&version.ID, &version.ScheduleID, &version.CatID, &version.TimeOfDay, &version.Portions, &version.PortionWeightG, &version.Active, &version.EffectiveFrom, &version.EffectiveTo, &version.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		versions = append(versions, version)
	}
	writeJSON(w, http.StatusOK, versions)
}

func (s *Server) handleCreateFeedingSchedule(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input FeedingScheduleInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.PortionWeightG == 0 {
		input.PortionWeightG = 10
	}
	if err := validateScheduleInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	timeOfDay, _ := normalizeTimeOfDay(input.TimeOfDay)
	active := true
	if input.Active != nil {
		active = *input.Active
	}
	tx, err := s.db.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer tx.Rollback(r.Context())
	schedule, err := scanSchedule(tx.QueryRow(r.Context(), `
		INSERT INTO feeding_schedules (cat_id, time_of_day, portions, portion_weight_g, active)
		VALUES ($1, $2, $3, $4, $5)
		RETURNING id, cat_id, time_of_day::text, portions, portion_weight_g, active, created_at, updated_at
	`, catID, timeOfDay, input.Portions, input.PortionWeightG, active))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if _, err := tx.Exec(r.Context(), `
		INSERT INTO feeding_schedule_versions (schedule_id, cat_id, time_of_day, portions, portion_weight_g, active, effective_from)
		VALUES ($1, $2, $3, $4, $5, $6, now())
	`, schedule.ID, catID, timeOfDay, input.Portions, input.PortionWeightG, active); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, schedule)
}

func (s *Server) handleUpdateFeedingSchedule(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid schedule id")
		return
	}
	var input FeedingScheduleInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateScheduleInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	timeOfDay, _ := normalizeTimeOfDay(input.TimeOfDay)
	active := true
	if input.Active != nil {
		active = *input.Active
	}
	tx, err := s.db.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer tx.Rollback(r.Context())
	var lockedID int64
	if err := tx.QueryRow(r.Context(), `SELECT id FROM feeding_schedules WHERE id = $1 FOR UPDATE`, id).Scan(&lockedID); errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "schedule not found")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if _, err := tx.Exec(r.Context(), `
		UPDATE feeding_schedule_versions SET effective_to = now()
		WHERE schedule_id = $1 AND effective_to IS NULL
	`, id); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	schedule, err := scanSchedule(tx.QueryRow(r.Context(), `
		UPDATE feeding_schedules SET time_of_day = $2, portions = $3, portion_weight_g = $4, active = $5, updated_at = now()
		WHERE id = $1
		RETURNING id, cat_id, time_of_day::text, portions, portion_weight_g, active, created_at, updated_at
	`, id, timeOfDay, input.Portions, input.PortionWeightG, active))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "schedule not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if _, err := tx.Exec(r.Context(), `
		INSERT INTO feeding_schedule_versions (schedule_id, cat_id, time_of_day, portions, portion_weight_g, active, effective_from)
		VALUES ($1, $2, $3, $4, $5, $6, now())
	`, schedule.ID, schedule.CatID, timeOfDay, input.Portions, input.PortionWeightG, active); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, schedule)
}

func (s *Server) handleDeleteFeedingSchedule(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid schedule id")
		return
	}
	tx, err := s.db.Begin(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer tx.Rollback(r.Context())
	var lockedID int64
	if err := tx.QueryRow(r.Context(), `SELECT id FROM feeding_schedules WHERE id = $1 FOR UPDATE`, id).Scan(&lockedID); errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "schedule not found")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if _, err := tx.Exec(r.Context(), `
		UPDATE feeding_schedule_versions SET effective_to = now()
		WHERE schedule_id = $1 AND effective_to IS NULL
	`, id); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	result, err := tx.Exec(r.Context(), `DELETE FROM feeding_schedules WHERE id = $1`, id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if result.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "schedule not found")
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func scanPortionEvent(row pgx.Row) (PortionEvent, error) {
	var event PortionEvent
	err := row.Scan(&event.ID, &event.CatID, &event.OccurredAt, &event.Portions, &event.PortionWeightG, &event.Source, &event.Notes, &event.CreatedAt)
	return event, err
}

const portionEventSelect = `SELECT id, cat_id, occurred_at, portions, portion_weight_g, source, notes, created_at FROM portion_events`

func (s *Server) handleListPortionEvents(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), portionEventSelect+` WHERE cat_id = $1 ORDER BY occurred_at DESC LIMIT 200`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	events := make([]PortionEvent, 0)
	for rows.Next() {
		var event PortionEvent
		if err := rows.Scan(&event.ID, &event.CatID, &event.OccurredAt, &event.Portions, &event.PortionWeightG, &event.Source, &event.Notes, &event.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		events = append(events, event)
	}
	writeJSON(w, http.StatusOK, events)
}

func (s *Server) handleCreatePortionEvent(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input PortionEventInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAt.IsZero() {
		input.OccurredAt = time.Now()
	}
	if input.PortionWeightG == 0 {
		input.PortionWeightG = 10
	}
	if input.Source == "" {
		input.Source = "manual"
	}
	if input.Portions == 0 || input.PortionWeightG <= 0 {
		writeError(w, http.StatusBadRequest, "portions must be non-zero and portion_weight_g must be greater than zero")
		return
	}
	event, err := scanPortionEvent(s.db.QueryRow(r.Context(), `
		INSERT INTO portion_events (cat_id, occurred_at, portions, portion_weight_g, source, notes)
		VALUES ($1, $2, $3, $4, $5, $6)
		RETURNING id, cat_id, occurred_at, portions, portion_weight_g, source, notes, created_at
	`, catID, input.OccurredAt, input.Portions, input.PortionWeightG, input.Source, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, event)
}

func (s *Server) handleUpdatePortionEvent(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid portion event id")
		return
	}
	var input PortionEventInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAt.IsZero() {
		input.OccurredAt = time.Now()
	}
	if input.PortionWeightG == 0 {
		input.PortionWeightG = 10
	}
	if input.Source == "" {
		input.Source = "manual"
	}
	if input.Portions == 0 || input.PortionWeightG <= 0 {
		writeError(w, http.StatusBadRequest, "portions must be non-zero and portion_weight_g must be greater than zero")
		return
	}
	event, err := scanPortionEvent(s.db.QueryRow(r.Context(), `
		UPDATE portion_events SET occurred_at = $2, portions = $3, portion_weight_g = $4, source = $5, notes = $6
		WHERE id = $1
		RETURNING id, cat_id, occurred_at, portions, portion_weight_g, source, notes, created_at
	`, id, input.OccurredAt, input.Portions, input.PortionWeightG, input.Source, input.Notes))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "portion event not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, event)
}

func (s *Server) handleDeletePortionEvent(w http.ResponseWriter, r *http.Request) {
	s.deleteByID(w, r, "portion_events", "portion event not found")
}

func scanBowlMeasurement(row pgx.Row) (BowlMeasurement, error) {
	var measurement BowlMeasurement
	err := row.Scan(&measurement.ID, &measurement.CatID, &measurement.MeasuredAt, &measurement.TotalWeightG, &measurement.EmptyBowlWeightG, &measurement.FoodWeightG, &measurement.Notes, &measurement.CreatedAt)
	return measurement, err
}

const bowlMeasurementSelect = `SELECT id, cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes, created_at FROM bowl_measurements`

func (s *Server) handleListBowlMeasurements(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), bowlMeasurementSelect+` WHERE cat_id = $1 ORDER BY measured_at DESC LIMIT 300`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	measurements := make([]BowlMeasurement, 0)
	for rows.Next() {
		var measurement BowlMeasurement
		if err := rows.Scan(&measurement.ID, &measurement.CatID, &measurement.MeasuredAt, &measurement.TotalWeightG, &measurement.EmptyBowlWeightG, &measurement.FoodWeightG, &measurement.Notes, &measurement.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		measurements = append(measurements, measurement)
	}
	writeJSON(w, http.StatusOK, measurements)
}

func (s *Server) handleCreateBowlMeasurement(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input BowlMeasurementInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAtInvalid() {
		writeError(w, http.StatusBadRequest, "measured_at is invalid")
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	if input.TotalWeightG < 0 {
		writeError(w, http.StatusBadRequest, "total_weight_g must be zero or greater")
		return
	}
	var bowlWeight float64
	if err := s.db.QueryRow(r.Context(), `SELECT bowl_weight_g FROM cats WHERE id = $1`, catID).Scan(&bowlWeight); errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "cat not found")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if input.TotalWeightG < bowlWeight {
		writeError(w, http.StatusBadRequest, "total_weight_g cannot be less than the empty bowl weight")
		return
	}
	foodWeight := input.TotalWeightG - bowlWeight
	measurement, err := scanBowlMeasurement(s.db.QueryRow(r.Context(), `
		INSERT INTO bowl_measurements (cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes)
		VALUES ($1, $2, $3, $4, $5, $6)
		RETURNING id, cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes, created_at
	`, catID, input.MeasuredAt, input.TotalWeightG, bowlWeight, foodWeight, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, measurement)
}

func (input BowlMeasurementInput) OccurredAtInvalid() bool {
	return !input.MeasuredAt.IsZero() && input.MeasuredAt.After(time.Now().Add(24*time.Hour))
}

func (s *Server) handleUpdateBowlMeasurement(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid bowl measurement id")
		return
	}
	var input BowlMeasurementInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAtInvalid() {
		writeError(w, http.StatusBadRequest, "measured_at is invalid")
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	if input.TotalWeightG < 0 {
		writeError(w, http.StatusBadRequest, "total_weight_g must be zero or greater")
		return
	}
	var bowlWeight float64
	if err := s.db.QueryRow(r.Context(), `SELECT empty_bowl_weight_g FROM bowl_measurements WHERE id = $1`, id).Scan(&bowlWeight); errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "bowl measurement not found")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if input.TotalWeightG < bowlWeight {
		writeError(w, http.StatusBadRequest, "total_weight_g cannot be less than the empty bowl weight")
		return
	}
	foodWeight := input.TotalWeightG - bowlWeight
	measurement, err := scanBowlMeasurement(s.db.QueryRow(r.Context(), `
		UPDATE bowl_measurements SET measured_at = $2, total_weight_g = $3, empty_bowl_weight_g = $4, food_weight_g = $5, notes = $6
		WHERE id = $1
		RETURNING id, cat_id, measured_at, total_weight_g, empty_bowl_weight_g, food_weight_g, notes, created_at
	`, id, input.MeasuredAt, input.TotalWeightG, bowlWeight, foodWeight, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, measurement)
}

func (s *Server) handleDeleteBowlMeasurement(w http.ResponseWriter, r *http.Request) {
	s.deleteByID(w, r, "bowl_measurements", "bowl measurement not found")
}

func scanCatWeight(row pgx.Row) (CatWeight, error) {
	var weight CatWeight
	err := row.Scan(&weight.ID, &weight.CatID, &weight.MeasuredAt, &weight.WeightG, &weight.Notes, &weight.CreatedAt)
	return weight, err
}

const catWeightSelect = `SELECT id, cat_id, measured_at, weight_g, notes, created_at FROM cat_weights`

func (s *Server) handleListCatWeights(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), catWeightSelect+` WHERE cat_id = $1 ORDER BY measured_at DESC LIMIT 300`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	weights := make([]CatWeight, 0)
	for rows.Next() {
		var weight CatWeight
		if err := rows.Scan(&weight.ID, &weight.CatID, &weight.MeasuredAt, &weight.WeightG, &weight.Notes, &weight.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		weights = append(weights, weight)
	}
	writeJSON(w, http.StatusOK, weights)
}

func (s *Server) handleCreateCatWeight(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input CatWeightInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	if input.WeightG <= 0 {
		writeError(w, http.StatusBadRequest, "weight_g must be greater than zero")
		return
	}
	weight, err := scanCatWeight(s.db.QueryRow(r.Context(), `
		INSERT INTO cat_weights (cat_id, measured_at, weight_g, notes)
		VALUES ($1, $2, $3, $4)
		RETURNING id, cat_id, measured_at, weight_g, notes, created_at
	`, catID, input.MeasuredAt, input.WeightG, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, weight)
}

func (s *Server) handleUpdateCatWeight(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat weight id")
		return
	}
	var input CatWeightInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	if input.WeightG <= 0 {
		writeError(w, http.StatusBadRequest, "weight_g must be greater than zero")
		return
	}
	weight, err := scanCatWeight(s.db.QueryRow(r.Context(), `
		UPDATE cat_weights SET measured_at = $2, weight_g = $3, notes = $4
		WHERE id = $1
		RETURNING id, cat_id, measured_at, weight_g, notes, created_at
	`, id, input.MeasuredAt, input.WeightG, input.Notes))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "cat weight not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, weight)
}

func (s *Server) handleDeleteCatWeight(w http.ResponseWriter, r *http.Request) {
	s.deleteByID(w, r, "cat_weights", "cat weight not found")
}

func scanIncident(row pgx.Row) (Incident, error) {
	var incident Incident
	err := row.Scan(&incident.ID, &incident.CatID, &incident.OccurredAt, &incident.Type, &incident.Title, &incident.Notes, &incident.CreatedAt)
	return incident, err
}

const incidentSelect = `SELECT id, cat_id, occurred_at, type, title, notes, created_at FROM incidents`

func (s *Server) handleListIncidents(w http.ResponseWriter, r *http.Request) {
	query := incidentSelect
	args := make([]any, 0)
	if raw := r.URL.Query().Get("cat_id"); raw != "" {
		catID, err := strconv.ParseInt(raw, 10, 64)
		if err != nil {
			writeError(w, http.StatusBadRequest, "invalid cat_id")
			return
		}
		query += ` WHERE cat_id = $1`
		args = append(args, catID)
	}
	query += ` ORDER BY occurred_at DESC LIMIT 500`
	rows, err := s.db.Query(r.Context(), query, args...)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	incidents := make([]Incident, 0)
	for rows.Next() {
		var incident Incident
		if err := rows.Scan(&incident.ID, &incident.CatID, &incident.OccurredAt, &incident.Type, &incident.Title, &incident.Notes, &incident.CreatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		incidents = append(incidents, incident)
	}
	writeJSON(w, http.StatusOK, incidents)
}

func (s *Server) handleCreateIncident(w http.ResponseWriter, r *http.Request) {
	var input IncidentInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAt.IsZero() {
		input.OccurredAt = time.Now()
	}
	if input.Type == "" {
		input.Type = "other"
	}
	if input.Title == "" {
		writeError(w, http.StatusBadRequest, "title is required")
		return
	}
	incident, err := scanIncident(s.db.QueryRow(r.Context(), `
		INSERT INTO incidents (cat_id, occurred_at, type, title, notes)
		VALUES ($1, $2, $3, $4, $5)
		RETURNING id, cat_id, occurred_at, type, title, notes, created_at
	`, input.CatID, input.OccurredAt, input.Type, input.Title, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, incident)
}

func (s *Server) handleUpdateIncident(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid incident id")
		return
	}
	var input IncidentInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if input.OccurredAt.IsZero() {
		input.OccurredAt = time.Now()
	}
	if input.Type == "" {
		input.Type = "other"
	}
	if input.Title == "" {
		writeError(w, http.StatusBadRequest, "title is required")
		return
	}
	incident, err := scanIncident(s.db.QueryRow(r.Context(), `
		UPDATE incidents SET occurred_at = $2, type = $3, title = $4, notes = $5
		WHERE id = $1
		RETURNING id, cat_id, occurred_at, type, title, notes, created_at
	`, id, input.OccurredAt, input.Type, input.Title, input.Notes))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "incident not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, incident)
}

func (s *Server) handleDeleteIncident(w http.ResponseWriter, r *http.Request) {
	s.deleteByID(w, r, "incidents", "incident not found")
}

func (s *Server) deleteByID(w http.ResponseWriter, r *http.Request, table, notFoundMessage string) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid id")
		return
	}
	result, err := s.db.Exec(r.Context(), `DELETE FROM `+table+` WHERE id = $1`, id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if result.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, notFoundMessage)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
