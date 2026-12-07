Sebastian Pucher, ECP77001 Econometrics I, Trinity College Dublin

Borrower or Lender? Drivers of Private Credit Loan Valuations: Evidence from Business Development Companies

Requirements:
- Stata/MP 18 (or SE/BE — MP not required, just slower)
- estout package (installed automatically by 03 and 04 if missing)

Folder structure:
data_submission/
  README.txt               
  raw/                            SEC BDC Data Set zips (12 files, Q1 2025 – Aug 2026)
  do/
    00_setup.do             Run this first, it sets globals and paths
    01_import.do            Import raw zips and append
    02_clean.do             Clean, merge, build estimation sample
    03_explore.do          Summary statistics
    04_regressions.do   Regressions, diagnostics, robustness
  ado/
    bdc_import.ado        Custom importer for SEC BDC data
  dta/                             (created by 01_import, creates per-period .dta files)
  out/                             (created by 01/02, appended and cleaned datasets)

How to replicate:
1. Open do/00_setup.do and change the line:

       global root "CHANGE_ME"

   to the full path where you saved data_submission/.

2. Run the do-files in order:

       do "$root/do/00_setup.do"
       do "$root/do/01_import.do"      
       do "$root/do/02_clean.do"       
       do "$root/do/03_explore.do"    
       do "$root/do/04_regressions.do"

Data source: SEC EDGAR BDC Data Sets: https://www.sec.gov/data-research/sec-markets-data/bdc-data-sets

Notes:
- The raw/ folder contains the original .zip files as downloaded from EDGAR.
  01_import.do unzips and imports them into dta/ automatically.
- dta/ includes the final estimation dataset (bdc_estimation.dta). To skip
  the import and cleaning steps, copy it to out/ and run 03 and 04 directly.
- 02_clean.do prints the sample filtering to the results window so you can verify the observation counts reported in the paper.
