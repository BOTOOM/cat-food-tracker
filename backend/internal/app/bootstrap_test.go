package app

import "testing"

func TestParseDatabaseTarget(t *testing.T) {
	target, err := parseDatabaseTarget("postgres://cat_food_app:secret@postgres:5432/cat_food_tracker?sslmode=disable")
	if err != nil {
		t.Fatalf("parse target: %v", err)
	}
	if target.user != "cat_food_app" || target.password != "secret" || target.database != "cat_food_tracker" {
		t.Fatalf("unexpected target: %#v", target)
	}
}

func TestParseDatabaseTargetRequiresDatabase(t *testing.T) {
	if _, err := parseDatabaseTarget("postgres://cat_food_app:secret@postgres:5432"); err == nil {
		t.Fatal("expected missing database error")
	}
}

func TestQuotePostgreSQLValues(t *testing.T) {
	if got := quoteIdentifier(`cat"food`); got != `"cat""food"` {
		t.Fatalf("unexpected quoted identifier: %s", got)
	}
	if got := quoteLiteral(`it's`); got != `$cat_food_tracker$it's$cat_food_tracker$` {
		t.Fatalf("unexpected quoted literal: %s", got)
	}
}
