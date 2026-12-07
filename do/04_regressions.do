* 04_regressions.do — Main regressions, diagnostics, and robustness checks.

capture ssc install estout

use "$out/bdc_estimation.dta", clear


* --- Main regressions ---

eststo clear

* Column 1: Pooled OLS
reg mark_w software spread leverage log_assets, ///
    vce(cluster cik)
eststo m1

* Column 2: + Quarter FE
reg mark_w software spread leverage log_assets i.qtr, ///
    vce(cluster cik)
eststo m2

* Column 3: + BDC FE (two-way LSDV)
quietly reg mark_w software spread leverage log_assets i.qtr i.bdc_id, ///
    vce(cluster cik)
eststo m3

* Joint test: H0: beta_leverage = beta_log_assets = 0
test leverage log_assets

esttab m1 m2 m3, ///
    keep(software spread leverage log_assets) ///
    order(software spread leverage log_assets) ///
    coeflabels( ///
        software   "Software" ///
        spread     "Spread" ///
        leverage   "Leverage" ///
        log_assets "Log(Assets)" ///
    ) ///
    indicate("Quarter FE = *.qtr" "BDC FE = *.bdc_id") ///
    mtitles("Pooled OLS" "+ Quarter FE" "+ BDC FE") ///
    se star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, labels("Observations" "R-squared") ///
        fmt(%12.0fc %9.3f))


* --- Diagnostic tests ---
* Re-estimate Column 1 without clustering (required by ovtest/hettest).

quietly reg mark_w software spread leverage log_assets
ovtest
hettest

predict yhat if e(sample), xb
predict res if e(sample), residual

twoway scatter res yhat, ///
    msymbol(point) msize(tiny) mcolor(navy%10) ///
    yline(0, lcolor(cranberry)) ///
    xtitle("Fitted values") ytitle("Residuals") ///
    title("Residuals vs. Fitted Values (Pooled OLS)") ///
    graphregion(color(white)) plotregion(color(white))
drop yhat res


* --- Robustness checks (all two-way FE, clustered by BDC) ---

* (a) Winsorize at 5/95
quietly sum mark if !missing(mark), detail
gen mark_w5 = mark
replace mark_w5 = r(p5) if mark_w5 < r(p5) & !missing(mark_w5)
replace mark_w5 = r(p95) if mark_w5 > r(p95) & !missing(mark_w5)

quietly reg mark_w5 software spread leverage log_assets i.qtr i.bdc_id, ///
    vce(cluster cik)
eststo r1
drop mark_w5

* (b) At least 5 quarters per BDC
egen cik_qtr_tag = tag(cik qtr)
bysort cik: egen n_qtrs = total(cik_qtr_tag)
drop cik_qtr_tag

quietly reg mark_w software spread leverage log_assets i.qtr i.bdc_id ///
    if n_qtrs >= 5, vce(cluster cik)
eststo r2
drop n_qtrs

* (c) Pre-shock only (before 2026q1)
quietly reg mark_w software spread leverage log_assets i.qtr i.bdc_id ///
    if qtr <= tq(2025q4), vce(cluster cik)
eststo r3

* (d) Lagged leverage and size (addresses simultaneity)
preserve
bysort cik qtr: keep if _n == 1
keep cik qtr leverage log_assets
egen qtr_n = group(qtr)
xtset cik qtr_n
gen L_leverage = L.leverage
gen L_log_assets = L.log_assets
keep cik qtr L_leverage L_log_assets
tempfile lagged
save `lagged'
restore

merge m:1 cik qtr using `lagged', nogenerate

quietly reg mark_w software spread L_leverage L_log_assets i.qtr i.bdc_id, ///
    vce(cluster cik)
eststo r4
drop L_leverage L_log_assets

esttab r1 r2 r3 r4, ///
    keep(software spread leverage log_assets L_leverage L_log_assets) ///
    order(software spread leverage log_assets L_leverage L_log_assets) ///
    coeflabels( ///
        software     "Software" ///
        spread       "Spread" ///
        leverage     "Leverage" ///
        log_assets   "Log(Assets)" ///
        L_leverage   "Leverage (t-1)" ///
        L_log_assets "Log(Assets) (t-1)" ///
    ) ///
    indicate("Quarter FE = *.qtr" "BDC FE = *.bdc_id") ///
    mtitles("Win. 5/95" ">= 5 Quarters" "Pre-Shock" "Lagged") ///
    se star(* 0.10 ** 0.05 *** 0.01) ///
    stats(N r2, labels("Observations" "R-squared") ///
        fmt(%12.0fc %9.3f))
