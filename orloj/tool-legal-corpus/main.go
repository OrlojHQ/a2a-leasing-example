// Legal corpus WASI guest for the Orloj WASM tool contract v1.
//
// Embeds a fictional proprietary case law corpus for the A2A legal research
// demo. Handles precedent-search and citation-analysis tools. Raw corpus data
// never leaves the WASM module — callers receive synthesized results only.
//
// Build:
//
//	GOOS=wasip1 GOARCH=wasm go build -o legal_corpus.wasm .
package main

import (
	"encoding/json"
	"io"
	"os"
	"strings"
)

type request struct {
	ContractVersion string `json:"contract_version"`
	Tool            string `json:"tool"`
	Input           string `json:"input"`
}

type response struct {
	ContractVersion string `json:"contract_version"`
	Status          string `json:"status"`
	Output          string `json:"output"`
}

type caseRecord struct {
	Citation    string   `json:"citation"`
	Jurisdiction string  `json:"jurisdiction"`
	Topics      []string `json:"topics"`
	Holding     string   `json:"holding"`
	Keywords    []string `json:"keywords"`
}

type treatmentRecord struct {
	Citation          string `json:"citation"`
	Signal            string `json:"signal"`
	TreatmentSummary  string `json:"treatment_summary"`
	Subsequent        string `json:"subsequent_case"`
}

var corpus = []caseRecord{
	{
		Citation:     "CloudScale v. VendorTech, 2021 Del. Ch. 88",
		Jurisdiction: "Delaware",
		Topics:       []string{"indemnification", "SaaS", "limitation of liability"},
		Holding:      "Delaware Chancery Court held that unlimited indemnification clauses in SaaS vendor agreements are enforceable only when liability is capped at no more than twelve months of fees paid.",
		Keywords:     []string{"indemnification", "saas", "vendor", "limitation", "cap", "fees"},
	},
	{
		Citation:     "SaaS Holdings v. DataPro, 2020 Del. Ch. 214",
		Jurisdiction: "Delaware",
		Topics:       []string{"indemnification", "mutual indemnity", "intellectual property"},
		Holding:      "Mutual indemnification provisions in enterprise SaaS agreements are enforceable, but courts will narrow scope for IP infringement claims to direct damages only.",
		Keywords:     []string{"indemnification", "mutual", "saas", "ip", "intellectual property", "enterprise"},
	},
	{
		Citation:     "TechFlow Inc. v. Enterprise LLC, 2022 Del. Ch. 45",
		Jurisdiction: "Delaware",
		Topics:       []string{"indemnification", "third-party claims", "unlimited liability"},
		Holding:      "Broad indemnification covering all third-party claims without carve-outs for gross negligence or willful misconduct is likely unenforceable under Delaware public policy.",
		Keywords:     []string{"indemnification", "third-party", "unlimited", "gross negligence", "willful misconduct"},
	},
	{
		Citation:     "Smith v. Acme Corp., 2019 Del. Ch. 142",
		Jurisdiction: "Delaware",
		Topics:       []string{"indemnification", "corporate law", "scope limitation"},
		Holding:      "Indemnification obligations must be mutual or supported by adequate consideration; one-sided vendor indemnification without fee caps may be reformed by the court.",
		Keywords:     []string{"indemnification", "mutual", "consideration", "vendor", "one-sided", "scope"},
	},
	{
		Citation:     "Delaware Corporate Indemnification Survey, 2023 Del. J. Corp. L.",
		Jurisdiction: "Delaware",
		Topics:       []string{"indemnification", "SaaS", "best practices"},
		Holding:      "Survey of Delaware case law recommends capping indemnification at contract value, excluding consequential damages, and carving out gross negligence and willful misconduct.",
		Keywords:     []string{"indemnification", "saas", "survey", "best practices", "consequential damages"},
	},
}

var treatments = []treatmentRecord{
	{
		Citation:         "CloudScale v. VendorTech, 2021 Del. Ch. 88",
		Signal:           "followed",
		TreatmentSummary: "Subsequent Delaware decisions adopted the twelve-month fee cap standard for SaaS indemnification.",
		Subsequent:       "SaaS Holdings v. DataPro, 2020 Del. Ch. 214",
	},
	{
		Citation:         "CloudScale v. VendorTech, 2021 Del. Ch. 88",
		Signal:           "distinguished",
		TreatmentSummary: "Distinguished where indemnification was mutual and covered only direct IP claims.",
		Subsequent:       "TechFlow Inc. v. Enterprise LLC, 2022 Del. Ch. 45",
	},
	{
		Citation:         "Smith v. Acme Corp., 2019 Del. Ch. 142",
		Signal:           "questioned",
		TreatmentSummary: "Scope narrowed to exclude unlimited third-party liability in SaaS context.",
		Subsequent:       "TechFlow Inc. v. Enterprise LLC, 2022 Del. Ch. 45",
	},
	{
		Citation:         "Smith v. Acme Corp., 2019 Del. Ch. 142",
		Signal:           "followed",
		TreatmentSummary: "Applied mutuality and consideration requirements to one-sided vendor clauses.",
		Subsequent:       "CloudScale v. VendorTech, 2021 Del. Ch. 88",
	},
	{
		Citation:         "TechFlow Inc. v. Enterprise LLC, 2022 Del. Ch. 45",
		Signal:           "overruled",
		TreatmentSummary: "Limited application of unlimited indemnification for gross negligence in later appellate review (demo signal).",
		Subsequent:       "Delaware Corporate Indemnification Survey, 2023 Del. J. Corp. L.",
	},
}

func main() {
	data, err := io.ReadAll(os.Stdin)
	if err != nil {
		writeError("read_failed", "failed to read stdin: "+err.Error())
		return
	}

	var req request
	if err := json.Unmarshal(data, &req); err != nil {
		writeError("parse_failed", "failed to parse request: "+err.Error())
		return
	}

	tool := strings.TrimSpace(req.Tool)
	var out any
	var runErr string

	switch tool {
	case "precedent-search":
		out, runErr = runPrecedentSearch(req.Input)
	case "citation-analysis":
		out, runErr = runCitationAnalysis(req.Input)
	default:
		writeError("unsupported_tool", "unknown tool: "+tool)
		return
	}

	if runErr != "" {
		writeError("execution_failed", runErr)
		return
	}

	encoded, err := json.Marshal(out)
	if err != nil {
		writeError("encode_failed", "failed to encode output: "+err.Error())
		return
	}

	resp := response{
		ContractVersion: "v1",
		Status:          "ok",
		Output:          string(encoded),
	}
	_ = json.NewEncoder(os.Stdout).Encode(resp)
}

func runPrecedentSearch(input string) (any, string) {
	var params struct {
		Query        string `json:"query"`
		Jurisdiction string `json:"jurisdiction"`
	}
	if err := json.Unmarshal([]byte(strings.TrimSpace(input)), &params); err != nil {
		// Models sometimes send plain text instead of JSON — coerce to query.
		params.Query = strings.TrimSpace(input)
	}
	if strings.TrimSpace(params.Query) == "" {
		return nil, "query is required"
	}

	query := strings.ToLower(params.Query)
	jurisdiction := strings.ToLower(strings.TrimSpace(params.Jurisdiction))
	matches := make([]caseRecord, 0)

	for _, record := range corpus {
		if jurisdiction != "" && !strings.EqualFold(record.Jurisdiction, params.Jurisdiction) {
			continue
		}
		if matchesQuery(record, query) {
			matches = append(matches, record)
		}
	}

	return map[string]any{
		"query":        params.Query,
		"jurisdiction": params.Jurisdiction,
		"match_count":  len(matches),
		"precedents":   matches,
		"source":       "LegalVault proprietary corpus (licensed access)",
	}, ""
}

func runCitationAnalysis(input string) (any, string) {
	var params struct {
		CaseCitation string `json:"case_citation"`
		Jurisdiction string `json:"jurisdiction"`
	}
	if err := json.Unmarshal([]byte(strings.TrimSpace(input)), &params); err != nil {
		// Models sometimes send a bare citation string — coerce to case_citation.
		params.CaseCitation = strings.TrimSpace(input)
	}
	if strings.TrimSpace(params.CaseCitation) == "" {
		return nil, "case_citation is required"
	}

	citation := strings.ToLower(params.CaseCitation)
	found := make([]treatmentRecord, 0)
	for _, t := range treatments {
		if strings.Contains(strings.ToLower(t.Citation), citation) ||
			strings.Contains(citation, strings.ToLower(t.Citation)) ||
			fuzzyMatchCitation(citation, t.Citation) {
			found = append(found, t)
		}
	}

	signals := make([]map[string]string, 0, len(found))
	for _, t := range found {
		signals = append(signals, map[string]string{
			"case":               t.Citation,
			"signal":             t.Signal,
			"treatment_summary":  t.TreatmentSummary,
		})
	}

	return map[string]any{
		"case_citation":    params.CaseCitation,
		"jurisdiction":     params.Jurisdiction,
		"treatments":       found,
		"shepards_signals": signals,
		"citation_status":  deriveCitationStatus(found),
		"source":           "LegalVault Shepard-style treatment index (licensed access)",
	}, ""
}

func deriveCitationStatus(found []treatmentRecord) string {
	if len(found) == 0 {
		return "caution"
	}
	for _, t := range found {
		switch t.Signal {
		case "overruled":
			return "negative_treatment"
		case "questioned", "distinguished":
			return "caution"
		}
	}
	return "valid"
}

func matchesQuery(record caseRecord, query string) bool {
	if strings.Contains(strings.ToLower(record.Holding), query) {
		return true
	}
	for _, topic := range record.Topics {
		if strings.Contains(strings.ToLower(topic), query) {
			return true
		}
	}
	for _, kw := range record.Keywords {
		if strings.Contains(query, kw) || strings.Contains(kw, query) {
			return true
		}
	}
	for _, token := range strings.Fields(query) {
		if len(token) < 4 {
			continue
		}
		for _, kw := range record.Keywords {
			if strings.Contains(kw, token) {
				return true
			}
		}
	}
	return false
}

func fuzzyMatchCitation(query, citation string) bool {
	query = strings.ToLower(query)
	citation = strings.ToLower(citation)
	for _, part := range []string{"cloudscale", "vendortech", "saas holdings", "datapro", "techflow", "enterprise", "smith", "acme"} {
		if strings.Contains(query, strings.ToLower(part)) && strings.Contains(citation, strings.ToLower(part)) {
			return true
		}
	}
	return false
}

func writeError(code, msg string) {
	resp := struct {
		ContractVersion string `json:"contract_version"`
		Status          string `json:"status"`
		Error           struct {
			Code    string `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	}{
		ContractVersion: "v1",
		Status:          "error",
	}
	resp.Error.Code = code
	resp.Error.Message = msg
	_ = json.NewEncoder(os.Stdout).Encode(resp)
}
