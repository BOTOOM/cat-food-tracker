package app

import (
	"context"
	"fmt"
	"strings"

	"github.com/jackc/pgx/v5"
)

type DatabaseBootstrapResult struct {
	UserCreated     bool
	DatabaseCreated bool
}

type databaseTarget struct {
	user     string
	password string
	database string
}

func parseDatabaseTarget(databaseURL string) (databaseTarget, error) {
	config, err := pgx.ParseConfig(databaseURL)
	if err != nil {
		return databaseTarget{}, fmt.Errorf("parse DATABASE_URL: %w", err)
	}
	target := databaseTarget{
		user:     config.User,
		password: config.Password,
		database: config.Database,
	}
	if target.user == "" {
		return databaseTarget{}, fmt.Errorf("DATABASE_URL must include a user")
	}
	if target.database == "" {
		return databaseTarget{}, fmt.Errorf("DATABASE_URL must include a database name")
	}
	return target, nil
}

// BootstrapDatabase creates the application role and database when an
// optional administrative connection is supplied. It is intentionally narrow:
// the application user owns only the dedicated database named in DATABASE_URL.
func BootstrapDatabase(ctx context.Context, adminURL, databaseURL string) (DatabaseBootstrapResult, error) {
	target, err := parseDatabaseTarget(databaseURL)
	if err != nil {
		return DatabaseBootstrapResult{}, err
	}
	conn, err := pgx.Connect(ctx, adminURL)
	if err != nil {
		return DatabaseBootstrapResult{}, fmt.Errorf("connect admin database: %w", err)
	}
	defer conn.Close(ctx)

	result := DatabaseBootstrapResult{}
	userName := quoteIdentifier(target.user)
	databaseName := quoteIdentifier(target.database)

	var userExists bool
	if err := conn.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = $1)`, target.user).Scan(&userExists); err != nil {
		return result, fmt.Errorf("check database role: %w", err)
	}
	if !userExists {
		if target.password == "" {
			return result, fmt.Errorf("DATABASE_URL must include a password when bootstrap creates the user")
		}
		if _, err := conn.Exec(ctx, fmt.Sprintf(`CREATE ROLE %s LOGIN PASSWORD %s`, userName, quoteLiteral(target.password))); err != nil {
			return result, fmt.Errorf("create database role: %w", err)
		}
		result.UserCreated = true
	} else if _, err := conn.Exec(ctx, fmt.Sprintf(`ALTER ROLE %s WITH LOGIN`, userName)); err != nil {
		return result, fmt.Errorf("enable database role login: %w", err)
	}

	var databaseExists bool
	if err := conn.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM pg_database WHERE datname = $1)`, target.database).Scan(&databaseExists); err != nil {
		return result, fmt.Errorf("check database: %w", err)
	}
	if !databaseExists {
		if _, err := conn.Exec(ctx, fmt.Sprintf(`CREATE DATABASE %s OWNER %s`, databaseName, userName)); err != nil {
			return result, fmt.Errorf("create database: %w", err)
		}
		result.DatabaseCreated = true
	}
	if _, err := conn.Exec(ctx, fmt.Sprintf(`GRANT ALL PRIVILEGES ON DATABASE %s TO %s`, databaseName, userName)); err != nil {
		return result, fmt.Errorf("grant database privileges: %w", err)
	}
	return result, nil
}

func quoteIdentifier(value string) string {
	return `"` + strings.ReplaceAll(value, `"`, `""`) + `"`
}

func quoteLiteral(value string) string {
	tag := "cat_food_tracker"
	for strings.Contains(value, "$"+tag+"$") {
		tag += "_x"
	}
	return "$" + tag + "$" + value + "$" + tag + "$"
}
