package app

import (
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

type Server struct {
	db       *pgxpool.Pool
	apiToken string
	location *time.Location
}

func NewServer(db *pgxpool.Pool, apiToken, timezone string) *Server {
	location, err := time.LoadLocation(timezone)
	if err != nil {
		location = time.UTC
	}
	return &Server{db: db, apiToken: apiToken, location: location}
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", s.handleHealth)

	mux.HandleFunc("GET /api/cats", s.handleListCats)
	mux.HandleFunc("POST /api/cats", s.handleCreateCat)
	mux.HandleFunc("GET /api/cats/{id}", s.handleGetCat)
	mux.HandleFunc("PUT /api/cats/{id}", s.handleUpdateCat)
	mux.HandleFunc("DELETE /api/cats/{id}", s.handleArchiveCat)

	mux.HandleFunc("GET /api/cats/{id}/feeding-schedules", s.handleListFeedingSchedules)
	mux.HandleFunc("GET /api/cats/{id}/feeding-schedule-versions", s.handleListFeedingScheduleVersions)
	mux.HandleFunc("POST /api/cats/{id}/feeding-schedules", s.handleCreateFeedingSchedule)
	mux.HandleFunc("PUT /api/feeding-schedules/{id}", s.handleUpdateFeedingSchedule)
	mux.HandleFunc("DELETE /api/feeding-schedules/{id}", s.handleDeleteFeedingSchedule)

	mux.HandleFunc("GET /api/cats/{id}/portion-events", s.handleListPortionEvents)
	mux.HandleFunc("POST /api/cats/{id}/portion-events", s.handleCreatePortionEvent)
	mux.HandleFunc("PUT /api/portion-events/{id}", s.handleUpdatePortionEvent)
	mux.HandleFunc("DELETE /api/portion-events/{id}", s.handleDeletePortionEvent)

	mux.HandleFunc("GET /api/cats/{id}/bowl-measurements", s.handleListBowlMeasurements)
	mux.HandleFunc("POST /api/cats/{id}/bowl-measurements", s.handleCreateBowlMeasurement)
	mux.HandleFunc("PUT /api/bowl-measurements/{id}", s.handleUpdateBowlMeasurement)
	mux.HandleFunc("DELETE /api/bowl-measurements/{id}", s.handleDeleteBowlMeasurement)

	mux.HandleFunc("GET /api/cats/{id}/cat-weights", s.handleListCatWeights)
	mux.HandleFunc("POST /api/cats/{id}/cat-weights", s.handleCreateCatWeight)
	mux.HandleFunc("PUT /api/cat-weights/{id}", s.handleUpdateCatWeight)
	mux.HandleFunc("DELETE /api/cat-weights/{id}", s.handleDeleteCatWeight)

	mux.HandleFunc("GET /api/wet-food-dishes", s.handleListWetFoodDishes)
	mux.HandleFunc("POST /api/wet-food-dishes", s.handleCreateWetFoodDish)
	mux.HandleFunc("PUT /api/wet-food-dishes/{id}", s.handleUpdateWetFoodDish)
	mux.HandleFunc("DELETE /api/wet-food-dishes/{id}", s.handleDeleteWetFoodDish)
	mux.HandleFunc("GET /api/cats/{id}/wet-food-entries", s.handleListWetFoodEntries)
	mux.HandleFunc("POST /api/cats/{id}/wet-food-entries", s.handleCreateWetFoodEntry)
	mux.HandleFunc("PUT /api/wet-food-entries/{id}", s.handleUpdateWetFoodEntry)
	mux.HandleFunc("DELETE /api/wet-food-entries/{id}", s.handleDeleteWetFoodEntry)

	mux.HandleFunc("GET /api/cats/{id}/health-records", s.handleListHealthRecords)
	mux.HandleFunc("POST /api/cats/{id}/health-records", s.handleCreateHealthRecord)
	mux.HandleFunc("PUT /api/health-records/{id}", s.handleUpdateHealthRecord)
	mux.HandleFunc("DELETE /api/health-records/{id}", s.handleDeleteHealthRecord)

	mux.HandleFunc("GET /api/incidents", s.handleListIncidents)
	mux.HandleFunc("POST /api/incidents", s.handleCreateIncident)
	mux.HandleFunc("PUT /api/incidents/{id}", s.handleUpdateIncident)
	mux.HandleFunc("DELETE /api/incidents/{id}", s.handleDeleteIncident)

	mux.HandleFunc("GET /api/cats/{id}/summary", s.handleCatSummary)

	return s.cors(s.auth(mux))
}

func (s *Server) auth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if s.apiToken == "" || r.URL.Path == "/health" {
			next.ServeHTTP(w, r)
			return
		}
		authorization := r.Header.Get("Authorization")
		if !strings.HasPrefix(authorization, "Bearer ") || strings.TrimPrefix(authorization, "Bearer ") != s.apiToken {
			writeError(w, http.StatusUnauthorized, "invalid or missing bearer token")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) cors(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(value)
}

func writeError(w http.ResponseWriter, status int, message string) {
	writeJSON(w, status, map[string]string{"error": message})
}

func decodeJSON(r *http.Request, dst any) error {
	decoder := json.NewDecoder(r.Body)
	return decoder.Decode(dst)
}

func pathID(r *http.Request) (int64, error) {
	return strconv.ParseInt(r.PathValue("id"), 10, 64)
}

func parseDate(value string) (*time.Time, error) {
	if value == "" {
		return nil, nil
	}
	parsed, err := time.Parse("2006-01-02", value)
	if err != nil {
		return nil, err
	}
	return &parsed, nil
}
