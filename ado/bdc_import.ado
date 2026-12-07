* bdc_import.ado
* Imports sub, num, and soi tables from a single SEC BDC zip file.
* Called once per period in 01_import.do (e.g. bdc_import 2025q3).
*
* Why this file is long:

* 1. The zip structure changed over time. Quarterly zips (2025q1–q4) put TSV files at the top level. Monthly zips (2026_01 onward) nest them in a datasets/ subfolder. The code checks both locations.

* 2. num.tsv is ~1.2 GB per month, mostly footnote text. I only import the first 9 columns (the numeric facts) to avoid running out of memory.

* 3. The cost and fair value columns in soi.tsv move across periods. The 2026 XBRL taxonomy renamed the tags (e.g. "Investment Owned, at Cost" became "Adjusted cost basis"), so the column position shifts. The Mata function at the bottom (bdc_findcols) reads the header row, searches for the right label by name, and returns the column number. Without it I'd have to manually look up the column for each period.

program define bdc_import
    version 16
    args p only
    if "`p'" == "" {
        di as err "usage: bdc_import 2025q3   or   bdc_import 2025q3 soi"
        exit 198
    }
    local d "$raw/`p'"
    local opts `"delimiters(tab) varnames(1) bindquote(strict) maxquotedrows(unlimited) encoding("utf-8") clear"'

    * Unzip if not already extracted
    capture confirm file "`d'/datasets/sub.tsv"
    local rc1 = _rc
    capture confirm file "`d'/sub.tsv"
    if `rc1' & _rc {
        di as txt "Unzipping `p'_bdc.zip ..."
        capture mkdir "`d'"
        local here "`c(pwd)'"
        quietly cd "`d'"
        unzipfile "$raw/`p'_bdc.zip", replace
        quietly cd "`here'"
    }

    * Monthly zips nest files in datasets/, quarterly zips don't
    local dd "`d'/datasets"
    capture confirm file "`dd'/sub.tsv"
    if _rc local dd "`d'"
    confirm file "`dd'/sub.tsv"

    if "`only'" != "soi" {
        * SUB
        import delimited using "`dd'/sub.tsv", `opts' stringcols(_all)
        gen period_file = "`p'"
        compress
        save "$dta/sub_`p'.dta", replace
        di as res "  sub: " _N " filings"

        * NUM — first 9 columns only to skip the giant footnote text column
        import delimited using "`dd'/num.tsv", `opts' colrange(1:9) ///
            numericcols(4 5 8 9) stringcols(1 2 3 6 7) asdouble
        if $num_firmlevel {
            keep if dimn == 0 // firm-level totals only
            drop segments
        }
        else recast strL segments
        gen period_file = "`p'"
        compress
        save "$dta/num_`p'.dta", replace
        di as res "  num: " _N " facts"
    }

    * SOI — check both locations
    local soi "`d'/soi.tsv"
    capture confirm file "`soi'"
    if _rc local soi "`dd'/soi.tsv"
    capture confirm file "`soi'"
    if _rc {
        di as err "  no soi.tsv for `p' - skipped"
        clear
        exit
    }

    * Import the 21 fixed columns and rename them
    import delimited using "`soi'", `opts' colrange(1:21) stringcols(_all)
    if c(k) == 0 {
        di as err "  soi for `p' is empty - saving 0-row stub"
        clear
        foreach v in adsh cik name ddate qtrs form filed period inlineurl cstm ///
            sector investment affiliation invtype rate spread maturity ///
            principal cost fairvalue pctnetassets period_file {
            gen str1 `v' = ""
        }
        save "$dta/soi_`p'.dta", replace
        di as res "  soi: 0 holdings"
        clear
        di as res "Done: `p'"
        exit
    }
    rename (_all) (adsh cik name ddate qtrs form filed period inlineurl cstm ///
                   sector investment affiliation invtype rate spread maturity ///
                   principal cost fairvalue pctnetassets)
    drop cost fairvalue // these come from the variable-position columns below
    gen long row = _n
    tempfile main
    save `main'

    * Build a list of all known header labels for cost and fair value.
    * The 2026 taxonomy renamed them, so the same data lives under
    * different column headers depending on the period.
    local lab_cost "Investment Owned, Cost|Investment Owned, at Cost|Adjusted cost basis"
    local lab_fairvalue "Investment Owned, Fair Value|Investment Owned, at Fair Value|Initial fair value of Investment"

    * If this period has a tag.tsv, also grab any labels listed there
    capture confirm file "`dd'/tag.tsv"
    if !_rc {
        import delimited using "`dd'/tag.tsv", `opts' stringcols(_all)
        keep if inlist(tag, "InvestmentOwnedAtCost", "InvestmentOwnedAtFairValue")
        forvalues i = 1/`=_N' {
            local l = tlabel[`i']
            if tag[`i'] == "InvestmentOwnedAtCost" local lab_cost `"`lab_cost'|`l'"'
            else                                   local lab_fairvalue `"`lab_fairvalue'|`l'"'
        }
    }

    * Find the column(s) matching each label and merge them on by row number
    foreach w in cost fairvalue {
        mata: st_local("cols", bdc_findcols(st_local("soi"), st_local("lab_`w'")))
        di as txt "  `w' found in column(s): `cols'"
        local n 0
        foreach k of local cols {
            local ++n
            import delimited using "`soi'", `opts' colrange(`k':`k') stringcols(1)
            rename * c_`w'`n'
            gen long row = _n
            merge 1:1 row using `main', nogen assert(match)
            save `main', replace
        }
    }

    * If multiple columns matched, take the first non-empty value
    use `main', clear
    foreach w in cost fairvalue {
        gen `w' = ""
        capture ds c_`w'*
        if !_rc {
            foreach v in `r(varlist)' {
                replace `w' = `v' if `w' == ""
            }
            drop c_`w'*
        }
    }
    sort row
    drop row
    order cost fairvalue, after(principal)
    gen period_file = "`p'"
    compress
    save "$dta/soi_`p'.dta", replace
    quietly count if cost != ""
    di as res "  soi: " _N " holdings (" r(N) " with cost)"
    clear
    di as res "Done: `p'"
end

* Mata helper: reads the first line of a tab-separated file and returns the
* column positions whose headers match any of the "|"-separated labels.
* e.g. bdc_findcols("soi.tsv", "Investment Owned, Cost|Adjusted cost basis")
*      might return "20" or "20 45" depending on the file.
version 16
mata:
string scalar bdc_findcols(string scalar file, string scalar labels)
{
    string rowvector h, L
    real rowvector idx
    real scalar i, j
    h = tokens(cat(file, 1, 1), char(9))
    h = select(h, h :!= char(9))
    L = tokens(labels, "|")
    L = select(L, L :!= "|")
    idx = J(1, 0, .)
    for (i = 1; i <= cols(h); i++) {
        for (j = 1; j <= cols(L); j++) {
            if (strlower(strtrim(h[i])) == strlower(strtrim(L[j]))) {
                idx = idx, i
                break
            }
        }
    }
    return(invtokens(strofreal(idx)))
}
end
