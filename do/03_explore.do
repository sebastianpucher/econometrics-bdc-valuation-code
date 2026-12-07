* 03_explore.do — Summary statistics.

capture ssc install estout

use "$out/bdc_estimation.dta", clear

eststo clear
estpost summarize mark_w spread software leverage log_assets, detail
eststo stats

esttab stats, ///
    cells("count(fmt(%12.0fc)) mean(fmt(%9.2fc)) sd(fmt(%9.2fc)) p50(fmt(%9.2fc)) min(fmt(%9.2fc)) max(fmt(%9.2fc))") ///
    label noobs nonumber nomtitles ///
    coeflabels( ///
        mark_w     "Mark" ///
        spread     "Spread" ///
        software   "Software" ///
        leverage   "Leverage" ///
        log_assets "Log(Assets)" ///
    )
