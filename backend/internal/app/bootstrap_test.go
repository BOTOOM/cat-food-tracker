package app

import (
	"encoding/hex"
	"testing"
)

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

func TestScramSHA256VerifierWithSalt(t *testing.T) {
	salt, err := hex.DecodeString("00112233445566778899aabbccddeeff")
	if err != nil {
		t.Fatal(err)
	}
	got := scramSHA256VerifierWithSalt("secret", salt, 4096)
	want := "SCRAM-SHA-256$4096:ABEiM0RVZneImaq7zN3u/w==$5XJlMgzFw8C0hPfNlsKFOAeVtalLgs7/ILelIXUTR64=:7oZiRPJcLrhfrnBvUQVT8pvy5rmntlceKaFug6hwhQU="
	if got != want {
		t.Fatalf("unexpected verifier\n got: %s\nwant: %s", got, want)
	}
}

func TestNormalizeSCRAMPassword(t *testing.T) {
	if got := normalizeSCRAMPassword("\uff21bc"); got != "Abc" {
		t.Fatalf("expected NFKC normalization, got %q", got)
	}
	raw := string([]byte{0xff, 0xfe})
	if got := normalizeSCRAMPassword(raw); got != raw {
		t.Fatalf("expected invalid UTF-8 to remain raw, got %q", got)
	}
}
