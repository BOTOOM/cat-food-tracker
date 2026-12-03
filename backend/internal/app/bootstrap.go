package app

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
	"github.com/xdg-go/stringprep"
	"golang.org/x/crypto/pbkdf2"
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
	result := DatabaseBootstrapResult{}
	if applicationDatabaseReady(ctx, databaseURL) {
		return result, nil
	}

	adminConfig, err := pgx.ParseConfig(adminURL)
	if err != nil {
		return DatabaseBootstrapResult{}, fmt.Errorf("parse DATABASE_ADMIN_URL: %w", err)
	}
	conn, err := pgx.ConnectConfig(ctx, adminConfig)
	if err != nil {
		return DatabaseBootstrapResult{}, fmt.Errorf("connect admin database: %w", err)
	}
	defer conn.Close(ctx)
	if err := useCatalogOnlySearchPath(ctx, conn); err != nil {
		return DatabaseBootstrapResult{}, fmt.Errorf("secure admin search path: %w", err)
	}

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
		verifier, err := scramSHA256Verifier(target.password)
		if err != nil {
			return result, fmt.Errorf("derive database password verifier: %w", err)
		}
		if _, err := conn.Exec(ctx, fmt.Sprintf(`CREATE ROLE %s LOGIN PASSWORD %s`, userName, quoteLiteral(verifier))); err != nil {
			return result, fmt.Errorf("create database role: %w", err)
		}
		result.UserCreated = true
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
	var hasDatabaseAccess bool
	if err := conn.QueryRow(ctx, `SELECT has_database_privilege($1, $2, 'CONNECT')`, target.user, target.database).Scan(&hasDatabaseAccess); err != nil {
		return result, fmt.Errorf("check database privileges: %w", err)
	}
	if !hasDatabaseAccess {
		if _, err := conn.Exec(ctx, fmt.Sprintf(`GRANT CONNECT ON DATABASE %s TO %s`, databaseName, userName)); err != nil {
			return result, fmt.Errorf("grant database privileges: %w", err)
		}
	}

	targetAdminConfig := adminConfig.Copy()
	targetAdminConfig.Database = target.database
	targetConn, err := pgx.ConnectConfig(ctx, targetAdminConfig)
	if err != nil {
		return result, fmt.Errorf("connect target database as admin: %w", err)
	}
	defer targetConn.Close(ctx)
	if err := useCatalogOnlySearchPath(ctx, targetConn); err != nil {
		return result, fmt.Errorf("secure target admin search path: %w", err)
	}
	var schemaExists bool
	if err := targetConn.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM information_schema.schemata WHERE schema_name = 'public')`).Scan(&schemaExists); err != nil {
		return result, fmt.Errorf("check public schema: %w", err)
	}
	if !schemaExists {
		if _, err := targetConn.Exec(ctx, `CREATE SCHEMA public`); err != nil {
			return result, fmt.Errorf("create public schema: %w", err)
		}
	}
	var hasSchemaUsage, hasSchemaCreate bool
	if err := targetConn.QueryRow(ctx, `SELECT
		COALESCE(has_schema_privilege($1, 'public', 'USAGE'), false),
		COALESCE(has_schema_privilege($1, 'public', 'CREATE'), false)`, target.user).Scan(&hasSchemaUsage, &hasSchemaCreate); err != nil {
		return result, fmt.Errorf("check schema privileges: %w", err)
	}
	if !hasSchemaUsage || !hasSchemaCreate {
		if _, err := targetConn.Exec(ctx, fmt.Sprintf(`GRANT USAGE, CREATE ON SCHEMA public TO %s`, userName)); err != nil {
			return result, fmt.Errorf("grant schema privileges: %w", err)
		}
	}
	return result, nil
}

func useCatalogOnlySearchPath(ctx context.Context, conn *pgx.Conn) error {
	_, err := conn.Exec(ctx, `SET search_path = pg_catalog`)
	return err
}

func applicationDatabaseReady(ctx context.Context, databaseURL string) bool {
	conn, err := pgx.Connect(ctx, databaseURL)
	if err != nil {
		return false
	}
	defer conn.Close(ctx)
	if err := useCatalogOnlySearchPath(ctx, conn); err != nil {
		return false
	}
	var hasSchemaUsage, hasSchemaCreate bool
	if err := conn.QueryRow(ctx, `SELECT
		COALESCE(has_schema_privilege(current_user, 'public', 'USAGE'), false),
		COALESCE(has_schema_privilege(current_user, 'public', 'CREATE'), false)`).Scan(&hasSchemaUsage, &hasSchemaCreate); err != nil {
		return false
	}
	return hasSchemaUsage && hasSchemaCreate
}

// PostgreSQL applies SASLprep when the password is valid UTF-8 and the
// profile accepts it; otherwise it deliberately falls back to the raw bytes.
func normalizeSCRAMPassword(password string) string {
	if !utf8.ValidString(password) {
		return password
	}
	normalized, err := stringprep.SASLprep.Prepare(password)
	if err != nil {
		return password
	}
	return normalized
}

func scramSHA256Verifier(password string) (string, error) {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return "", err
	}
	return scramSHA256VerifierWithSalt(password, salt, 4096), nil
}

func scramSHA256VerifierWithSalt(password string, salt []byte, iterations int) string {
	normalizedPassword := normalizeSCRAMPassword(password)
	saltedPassword := pbkdf2.Key([]byte(normalizedPassword), salt, iterations, 32, sha256.New)
	clientKey := hmacSHA256(saltedPassword, []byte("Client Key"))
	storedKey := sha256.Sum256(clientKey)
	serverKey := hmacSHA256(saltedPassword, []byte("Server Key"))
	return fmt.Sprintf(
		"SCRAM-SHA-256$%d:%s$%s:%s",
		iterations,
		base64.StdEncoding.EncodeToString(salt),
		base64.StdEncoding.EncodeToString(storedKey[:]),
		base64.StdEncoding.EncodeToString(serverKey),
	)
}

func hmacSHA256(key, message []byte) []byte {
	hash := hmac.New(sha256.New, key)
	_, _ = hash.Write(message)
	return hash.Sum(nil)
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
