package app

import (
	"errors"
	"net/http"
	"strings"

	"github.com/jackc/pgx/v5"
)

var validHealthCategories = map[string]bool{
	"vaccine":    true,
	"surgery":    true,
	"medication": true,
	"deworming":  true,
}

func validateHealthRecordInput(input HealthRecordInput) error {
	input.Category = strings.TrimSpace(input.Category)
	if !validHealthCategories[input.Category] {
		return errors.New("category must be vaccine, surgery, medication, or deworming")
	}
	if strings.TrimSpace(input.Name) == "" {
		return errors.New("name is required")
	}
	occurredOn, err := parseDate(input.OccurredOn)
	if err != nil || occurredOn == nil {
		return errors.New("occurred_on must use YYYY-MM-DD")
	}
	nextDueOn, err := parseDate(input.NextDueOn)
	if err != nil {
		return errors.New("next_due_on must use YYYY-MM-DD")
	}
	if nextDueOn != nil && nextDueOn.Before(*occurredOn) {
		return errors.New("next_due_on cannot be before occurred_on")
	}
	return nil
}

func scanHealthRecord(row pgx.Row) (HealthRecord, error) {
	var record HealthRecord
	err := row.Scan(
		&record.ID,
		&record.CatID,
		&record.Category,
		&record.Name,
		&record.OccurredOn,
		&record.NextDueOn,
		&record.Dosage,
		&record.Frequency,
		&record.Notes,
		&record.CreatedAt,
		&record.UpdatedAt,
	)
	return record, err
}

const healthRecordSelect = `SELECT id, cat_id, category, name, occurred_on, next_due_on, dosage, frequency, notes, created_at, updated_at FROM health_records`
const healthRecordReturning = `RETURNING id, cat_id, category, name, occurred_on, next_due_on, dosage, frequency, notes, created_at, updated_at`

func (s *Server) handleListHealthRecords(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	category := strings.TrimSpace(r.URL.Query().Get("category"))
	args := []any{catID}
	query := healthRecordSelect + ` WHERE cat_id = $1`
	if category != "" {
		if !validHealthCategories[category] {
			writeError(w, http.StatusBadRequest, "invalid health category")
			return
		}
		query += ` AND category = $2`
		args = append(args, category)
	}
	query += ` ORDER BY occurred_on DESC, id DESC LIMIT 300`
	rows, err := s.db.Query(r.Context(), query, args...)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	records := make([]HealthRecord, 0)
	for rows.Next() {
		var record HealthRecord
		if err := rows.Scan(
			&record.ID,
			&record.CatID,
			&record.Category,
			&record.Name,
			&record.OccurredOn,
			&record.NextDueOn,
			&record.Dosage,
			&record.Frequency,
			&record.Notes,
			&record.CreatedAt,
			&record.UpdatedAt,
		); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		records = append(records, record)
	}
	writeJSON(w, http.StatusOK, records)
}

func (s *Server) handleCreateHealthRecord(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input HealthRecordInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateHealthRecordInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	occurredOn, _ := parseDate(input.OccurredOn)
	nextDueOn, _ := parseDate(input.NextDueOn)
	record, err := scanHealthRecord(s.db.QueryRow(r.Context(), `
		INSERT INTO health_records (cat_id, category, name, occurred_on, next_due_on, dosage, frequency, notes)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		`+healthRecordReturning,
		catID,
		strings.TrimSpace(input.Category),
		strings.TrimSpace(input.Name),
		occurredOn,
		nextDueOn,
		strings.TrimSpace(input.Dosage),
		strings.TrimSpace(input.Frequency),
		strings.TrimSpace(input.Notes),
	))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, record)
}

func (s *Server) handleUpdateHealthRecord(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid health record id")
		return
	}
	var input HealthRecordInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateHealthRecordInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	occurredOn, _ := parseDate(input.OccurredOn)
	nextDueOn, _ := parseDate(input.NextDueOn)
	record, err := scanHealthRecord(s.db.QueryRow(r.Context(), `
		UPDATE health_records SET category = $2, name = $3, occurred_on = $4, next_due_on = $5, dosage = $6, frequency = $7, notes = $8, updated_at = now()
		WHERE id = $1
		`+healthRecordReturning,
		id,
		strings.TrimSpace(input.Category),
		strings.TrimSpace(input.Name),
		occurredOn,
		nextDueOn,
		strings.TrimSpace(input.Dosage),
		strings.TrimSpace(input.Frequency),
		strings.TrimSpace(input.Notes),
	))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "health record not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, record)
}

func (s *Server) handleDeleteHealthRecord(w http.ResponseWriter, r *http.Request) {
	s.deleteByID(w, r, "health_records", "health record not found")
}
