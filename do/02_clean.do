* 02_clean.do — Clean, merge, and build the estimation panel.


* --- Clean SUB: deduplicate amended filings ---

use "$out/bdc_sub.dta", clear
destring cik fy, replace
foreach v in filed period {
    capture drop `v'_d
    gen `v'_d = date(`v', "YMD")
    format `v'_d %td
}

* Keep only the latest filing per BDC-period (drops amendments)
bysort cik period_d (filed_d): keep if _n == _N
save "$out/bdc_sub.dta", replace


* --- Lender characteristics from NUM ---
* Reshape balance-sheet items to one row per filing, save to tempfile.

use "$out/bdc_num.dta", clear

keep if qtrs == 0 & uom == "USD"
keep if inlist(tag, "Assets", "Liabilities", "StockholdersEquity", ///
    "InvestmentOwnedAtCost", "InvestmentOwnedAtFairValue")

collapse (max) value, by(adsh tag)

encode tag, gen(tag_n)
drop tag
reshape wide value, i(adsh) j(tag_n)

* Alphabetical encoding: 1=Assets 2=InvCost 3=InvFV 4=Liabilities 5=Equity
rename value1 assets
rename value2 total_cost
rename value3 total_fv
rename value4 liabilities
rename value5 equity

gen leverage = liabilities / assets if !missing(liabilities) & assets > 0
gen log_assets = ln(assets) if assets > 0

tempfile lender_chars
save `lender_chars'


* --- Clean Schedule of Investments ---

use "$out/bdc_soi.dta", clear
destring cik qtrs cstm rate spread principal cost fairvalue ///
    pctnetassets, replace
foreach v in ddate filed period maturity {
    capture drop `v'_d
    gen `v'_d = date(`v', "YMD")
    format `v'_d %td
}
format principal cost fairvalue %18.0fc

drop if !missing(ddate_d) & !missing(period_d) & ddate_d != period_d // prior-period reprints
drop if missing(investment) | strtrim(investment) == "" // empty rows

* Keep only filings that survived the amendment dedup above
merge m:1 adsh using "$out/bdc_sub.dta", keep(match) nogenerate ///
    keepusing(adsh)

* Remove joint-venture doubles
duplicates drop adsh investment principal cost fairvalue, force

gen mark = 100 * fairvalue / cost if !missing(fairvalue) ///
    & !missing(cost) & cost > 0
label var mark "Fair value / cost x 100"


* --- Merge SUB and lender characteristics onto SOI ---

merge m:1 adsh using "$out/bdc_sub.dta", ///
    keepusing(cik name filed_d period_d period_file) ///
    keep(match master) gen(_merge_sub)
count if _merge_sub == 1
drop _merge_sub

merge m:1 adsh using `lender_chars', keep(match master) gen(_merge_num)
drop _merge_num


* --- Panel IDs and event time ---

egen bdc_id = group(cik)
gen qtr = qofd(period_d)
format qtr %tq
egen bdc_q = group(cik qtr)
gen event_q = qtr - tq(2025q3)


* --- Industry classification ---
* SOI has no industry code. Some BDCs write industry into the description.
* I flag software holdings by keyword, then restrict to BDCs that report
* industry labels so non-software is reliably not software.

gen software = 0
replace software = 1 if strpos(investment, "Industry Software") > 0
replace software = 1 if strpos(investment, "Software & Services") > 0
replace software = 1 if strpos(investment, "Software and Services") > 0
replace software = 1 if strpos(investment, "Internet Software") > 0
replace software = 1 if strpos(investment, "Software Publishers") > 0

* Identify BDCs that use "Industry ..." keyword
gen has_ind_tag = strpos(lower(investment), "industry") > 0
bysort cik: egen reports_industry = max(has_ind_tag)

* Also catch BDCs using GICS-style sector prefixes
gen has_sector_prefix = 0
foreach s in "Software & Services" "Health Care" "Commercial Services" ///
    "Professional Services" "Chemicals" "Insurance" "Machinery" ///
    "Financial Services" "Aerospace" "Media" "Pharmaceuticals" ///
    "Food Products" "Leisure Products" "Building Products" ///
    "Containers & Packaging" "Diversified Consumer" ///
    "Trading Companies" "Capital Equipment" {
    replace has_sector_prefix = 1 ///
        if strpos(investment, "`s'") > 0 & reports_industry == 0
}
bysort cik: egen has_sector_bdc = max(has_sector_prefix)
replace reports_industry = 1 if has_sector_bdc == 1
drop has_ind_tag has_sector_prefix has_sector_bdc

keep if reports_industry == 1


* --- Holding ID ---

egen holding_id = group(adsh investment)


* --- Save full panel ---

drop ddate ddate_d filed filed_d period maturity inlineurl cstm sector ///
    affiliation invtype rate form qtrs pctnetassets total_cost total_fv ///
    liabilities reports_industry period_file

compress
save "$out/bdc_panel.dta", replace


* --- Build estimation sample ---
* Applies restrictions described in the paper and saves separately.

di _n "Cleaned panel: " _N
keep if !missing(spread) // floating-rate only
di "Floating-rate: " _N

keep if cost > 10000 & fairvalue > 10000 // drop equity stubs, workout positions
di "Cost & FV > $10k: " _N

* Drop negative spreads (SOFR floor artifacts), percent-unit reporters, outliers
keep if spread > 0 & spread < 0.15
di "Spread in (0, 0.15): " _N

replace spread = spread * 100 // rescale decimal -> percentage points

keep if (leverage >= 0.05 & leverage <= 0.9) | missing(leverage)
di "Leverage 5-90%: " _N

* Require at least 3 quarters per BDC
egen cik_qtr_tag = tag(cik qtr)
bysort cik: egen n_qtrs = total(cik_qtr_tag)
drop cik_qtr_tag
keep if n_qtrs >= 3
drop n_qtrs
di ">= 3 quarters: " _N

* Winsorize mark at 1/99
quietly sum mark if !missing(mark), detail
gen mark_w = mark
replace mark_w = r(p1) if mark_w < r(p1) & !missing(mark_w)
replace mark_w = r(p99) if mark_w > r(p99) & !missing(mark_w)
label var mark_w "Mark (winsorized at p1/p99)"

keep if !missing(mark_w) & !missing(leverage)

quietly tab cik
di _n "Estimation sample: " _N " holdings, " r(r) " BDCs"

compress
save "$out/bdc_estimation.dta", replace
