package main

import (
	"context"
	"log"
	"net/http"
	"os"
	"time"
	_ "time/tzdata"

	"cat-food-tracker/backend/internal/app"

	"github.com/jackc/pgx/v5/pgxpool"
)

func main() {
	port := getenv("PORT", "8080")
	databaseURL := os.Getenv("DATABASE_URL")
	if databaseURL == "" {
		log.Fatal("DATABASE_URL is required")
	}
	apiToken := os.Getenv("API_TOKEN")
	if apiToken == "" {
		log.Fatal("API_TOKEN is required")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if adminURL := os.Getenv("DATABASE_ADMIN_URL"); adminURL != "" {
		bootstrap, err := app.BootstrapDatabase(ctx, adminURL, databaseURL)
		if err != nil {
			log.Fatalf("bootstrap database: %v", err)
		}
		if bootstrap.UserCreated || bootstrap.DatabaseCreated {
			log.Printf("database bootstrap complete: user_created=%t database_created=%t", bootstrap.UserCreated, bootstrap.DatabaseCreated)
		}
	}

	pool, err := pgxpool.New(ctx, databaseURL)
	if err != nil {
		log.Fatalf("connect database: %v", err)
	}
	defer pool.Close()

	if err := pool.Ping(ctx); err != nil {
		log.Fatalf("ping database: %v", err)
	}

	if err := app.RunMigrations(ctx, pool); err != nil {
		log.Fatalf("run migrations: %v", err)
	}

	server := app.NewServer(pool, apiToken, getenv("TIMEZONE", "America/Bogota"))
	httpServer := &http.Server{
		Addr:              ":" + port,
		Handler:           server.Routes(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
	}
	log.Printf("cat food tracker API listening on :%s", port)
	log.Fatal(httpServer.ListenAndServe())
}

func getenv(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}
