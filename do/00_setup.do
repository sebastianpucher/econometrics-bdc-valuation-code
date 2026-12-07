* 00_setup.do — Run once per session before any other do-file.

clear all
set more off

* --- Change this path to where you saved data_submission/ ---
global root "CHANGE_ME"

global raw  "$root/raw"
global dta  "$root/dta"
global out  "$root/out"
global do   "$root/do"

capture mkdir "$dta"
capture mkdir "$out"

* Folder names in raw/ for each filing period
global periods ///
    2025q1 2025q2 2025q3 2025q4 ///
    2026_01 2026_02 2026_03 2026_04 2026_05 2026_06 ///
    2026_07 2026_08

global num_firmlevel 1 // used by bdc_import.ado

adopath + "$root/ado"
capture program drop bdc_import
