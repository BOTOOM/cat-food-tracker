package app

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func scanWetFoodDish(row pgx.Row) (WetFoodDish, error) {
	var dish WetFoodDish
	err := row.Scan(&dish.ID, &dish.Name, &dish.EmptyWeightG, &dish.Active, &dish.CreatedAt, &dish.UpdatedAt)
	return dish, err
}

const wetFoodDishSelect = `SELECT id, name, empty_weight_g, active, created_at, updated_at FROM wet_food_dishes`

func validateWetFoodDishInput(input WetFoodDishInput) error {
	if strings.TrimSpace(input.Name) == "" {
		return errors.New("name is required")
	}
	if input.EmptyWeightG < 0 {
		return errors.New("empty_weight_g must be zero or greater")
	}
	return nil
}

func (s *Server) handleListWetFoodDishes(w http.ResponseWriter, r *http.Request) {
	query := wetFoodDishSelect + ` WHERE active = TRUE`
	if r.URL.Query().Get("include_inactive") == "true" {
		query = wetFoodDishSelect
	}
	rows, err := s.db.Query(r.Context(), query+` ORDER BY lower(name)`)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	dishes := make([]WetFoodDish, 0)
	for rows.Next() {
		var dish WetFoodDish
		if err := rows.Scan(&dish.ID, &dish.Name, &dish.EmptyWeightG, &dish.Active, &dish.CreatedAt, &dish.UpdatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		dishes = append(dishes, dish)
	}
	writeJSON(w, http.StatusOK, dishes)
}

func (s *Server) handleCreateWetFoodDish(w http.ResponseWriter, r *http.Request) {
	var input WetFoodDishInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	input.Name = strings.TrimSpace(input.Name)
	if err := validateWetFoodDishInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	dish, err := scanWetFoodDish(s.db.QueryRow(r.Context(), `
		INSERT INTO wet_food_dishes (name, empty_weight_g)
		VALUES ($1, $2)
		RETURNING id, name, empty_weight_g, active, created_at, updated_at
	`, input.Name, input.EmptyWeightG))
	if err != nil {
		if strings.Contains(err.Error(), "wet_food_dishes_active_name_unique_idx") {
			writeError(w, http.StatusConflict, "a wet food dish with that name already exists")
			return
		}
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, dish)
}

func (s *Server) handleUpdateWetFoodDish(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid wet food dish id")
		return
	}
	var input WetFoodDishInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	input.Name = strings.TrimSpace(input.Name)
	if err := validateWetFoodDishInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	var conflicting bool
	if err := s.db.QueryRow(r.Context(), `SELECT EXISTS(SELECT 1 FROM wet_food_entries WHERE dish_id = $1 AND total_weight_g < $2)`, id, input.EmptyWeightG).Scan(&conflicting); err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if conflicting {
		writeError(w, http.StatusBadRequest, "empty_weight_g is greater than an existing total measurement")
		return
	}
	dish, err := scanWetFoodDish(s.db.QueryRow(r.Context(), `
		UPDATE wet_food_dishes SET name = $2, empty_weight_g = $3, updated_at = now()
		WHERE id = $1 AND active = TRUE
		RETURNING id, name, empty_weight_g, active, created_at, updated_at
	`, id, input.Name, input.EmptyWeightG))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "wet food dish not found")
		return
	}
	if err != nil {
		if strings.Contains(err.Error(), "wet_food_dishes_active_name_unique_idx") {
			writeError(w, http.StatusConflict, "a wet food dish with that name already exists")
			return
		}
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, dish)
}

func (s *Server) handleDeleteWetFoodDish(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid wet food dish id")
		return
	}
	result, err := s.db.Exec(r.Context(), `UPDATE wet_food_dishes SET active = FALSE, updated_at = now() WHERE id = $1 AND active = TRUE`, id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if result.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "wet food dish not found")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func scanWetFoodEntry(row pgx.Row) (WetFoodEntry, error) {
	var entry WetFoodEntry
	err := row.Scan(&entry.ID, &entry.CatID, &entry.DishID, &entry.DishName, &entry.EmptyWeightG, &entry.MeasuredAt, &entry.TotalWeightG, &entry.WetFoodWeightG, &entry.Notes, &entry.CreatedAt, &entry.UpdatedAt)
	return entry, err
}

const wetFoodEntrySelect = `
	SELECT e.id, e.cat_id, e.dish_id, d.name, d.empty_weight_g, e.measured_at, e.total_weight_g,
		e.total_weight_g - d.empty_weight_g AS wet_food_weight_g, e.notes, e.created_at, e.updated_at
	FROM wet_food_entries e
	JOIN wet_food_dishes d ON d.id = e.dish_id
`

func validateWetFoodEntryInput(input WetFoodEntryInput) error {
	if input.DishID <= 0 {
		return errors.New("dish_id is required")
	}
	if input.TotalWeightG < 0 {
		return errors.New("total_weight_g must be zero or greater")
	}
	if !input.MeasuredAt.IsZero() && input.MeasuredAt.After(time.Now().Add(24*time.Hour)) {
		return errors.New("measured_at is invalid")
	}
	return nil
}

func (s *Server) activeWetFoodDishWeight(r *http.Request, dishID int64) (float64, error) {
	var weight float64
	err := s.db.QueryRow(r.Context(), `SELECT empty_weight_g FROM wet_food_dishes WHERE id = $1 AND active = TRUE`, dishID).Scan(&weight)
	return weight, err
}

func (s *Server) handleListWetFoodEntries(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	rows, err := s.db.Query(r.Context(), wetFoodEntrySelect+` WHERE e.cat_id = $1 ORDER BY e.measured_at DESC LIMIT 300`, catID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()
	entries := make([]WetFoodEntry, 0)
	for rows.Next() {
		var entry WetFoodEntry
		if err := rows.Scan(&entry.ID, &entry.CatID, &entry.DishID, &entry.DishName, &entry.EmptyWeightG, &entry.MeasuredAt, &entry.TotalWeightG, &entry.WetFoodWeightG, &entry.Notes, &entry.CreatedAt, &entry.UpdatedAt); err != nil {
			writeError(w, http.StatusInternalServerError, err.Error())
			return
		}
		entries = append(entries, entry)
	}
	writeJSON(w, http.StatusOK, entries)
}

func (s *Server) handleCreateWetFoodEntry(w http.ResponseWriter, r *http.Request) {
	catID, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid cat id")
		return
	}
	var input WetFoodEntryInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateWetFoodEntryInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	emptyWeight, err := s.activeWetFoodDishWeight(r, input.DishID)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusBadRequest, "wet food dish not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if input.TotalWeightG < emptyWeight {
		writeError(w, http.StatusBadRequest, "total_weight_g cannot be less than the empty dish weight")
		return
	}
	entry, err := scanWetFoodEntry(s.db.QueryRow(r.Context(), `
		WITH inserted AS (
			INSERT INTO wet_food_entries (cat_id, dish_id, measured_at, total_weight_g, notes)
			VALUES ($1, $2, $3, $4, $5)
			RETURNING *
		)
		SELECT e.id, e.cat_id, e.dish_id, d.name, d.empty_weight_g, e.measured_at, e.total_weight_g,
			e.total_weight_g - d.empty_weight_g AS wet_food_weight_g, e.notes, e.created_at, e.updated_at
		FROM inserted e
		JOIN wet_food_dishes d ON d.id = e.dish_id
	`, catID, input.DishID, input.MeasuredAt, input.TotalWeightG, input.Notes))
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, entry)
}

func (s *Server) handleUpdateWetFoodEntry(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid wet food entry id")
		return
	}
	var input WetFoodEntryInput
	if err := decodeJSON(r, &input); err != nil {
		writeError(w, http.StatusBadRequest, "invalid JSON body")
		return
	}
	if err := validateWetFoodEntryInput(input); err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	if input.MeasuredAt.IsZero() {
		input.MeasuredAt = time.Now()
	}
	var currentDishID int64
	if err := s.db.QueryRow(r.Context(), `SELECT dish_id FROM wet_food_entries WHERE id = $1`, id).Scan(&currentDishID); errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "wet food entry not found")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	var emptyWeight float64
	err = s.db.QueryRow(r.Context(), `
		SELECT empty_weight_g FROM wet_food_dishes
		WHERE id = $1 AND (active = TRUE OR id = $2)
	`, input.DishID, currentDishID).Scan(&emptyWeight)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusBadRequest, "wet food dish not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if input.TotalWeightG < emptyWeight {
		writeError(w, http.StatusBadRequest, "total_weight_g cannot be less than the empty dish weight")
		return
	}
	entry, err := scanWetFoodEntry(s.db.QueryRow(r.Context(), `
		WITH updated AS (
			UPDATE wet_food_entries SET dish_id = $2, measured_at = $3, total_weight_g = $4, notes = $5, updated_at = now()
			WHERE id = $1
			RETURNING *
		)
		SELECT e.id, e.cat_id, e.dish_id, d.name, d.empty_weight_g, e.measured_at, e.total_weight_g,
			e.total_weight_g - d.empty_weight_g AS wet_food_weight_g, e.notes, e.created_at, e.updated_at
		FROM updated e
		JOIN wet_food_dishes d ON d.id = e.dish_id
	`, id, input.DishID, input.MeasuredAt, input.TotalWeightG, input.Notes))
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "wet food entry not found")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, entry)
}

func (s *Server) wetFoodConsumptionByDate(r *http.Request, catID int64, from, to time.Time) (map[string]float64, error) {
	rows, err := s.db.Query(r.Context(), `
		SELECT e.measured_at, e.total_weight_g - d.empty_weight_g
		FROM wet_food_entries e
		JOIN wet_food_dishes d ON d.id = e.dish_id
		WHERE e.cat_id = $1 AND e.measured_at >= $2 AND e.measured_at <= $3
	`, catID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	byDate := make(map[string]float64)
	for rows.Next() {
		var measuredAt time.Time
		var grams float64
		if err := rows.Scan(&measuredAt, &grams); err != nil {
			return nil, err
		}
		byDate[measuredAt.In(s.location).Format("2006-01-02")] += grams
	}
	return byDate, rows.Err()
}

func (s *Server) handleDeleteWetFoodEntry(w http.ResponseWriter, r *http.Request) {
	id, err := pathID(r)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid wet food entry id")
		return
	}
	result, err := s.db.Exec(r.Context(), `DELETE FROM wet_food_entries WHERE id = $1`, id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if result.RowsAffected() == 0 {
		writeError(w, http.StatusNotFound, "wet food entry not found")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
