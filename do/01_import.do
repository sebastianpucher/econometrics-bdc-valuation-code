* 01_import.do — Import raw SEC BDC data and append into one file per table.

bdc_import 2025q1
bdc_import 2025q2
bdc_import 2025q3
bdc_import 2025q4
bdc_import 2026_01
bdc_import 2026_02
bdc_import 2026_03
bdc_import 2026_04
bdc_import 2026_05
bdc_import 2026_06
bdc_import 2026_07
bdc_import 2026_08

* Append all periods into one file per table
foreach t in sub num soi {
    clear
    foreach p of global periods {
        capture confirm file "$dta/`t'_`p'.dta"
        if _rc di as err "missing: `t'_`p'.dta (run bdc_import `p')"
        else   append using "$dta/`t'_`p'.dta"
    }
    compress
    save "$out/bdc_`t'.dta", replace
    di as res "`t': " _N " rows"
}
