* ==============================================================================
* Concussions in the Classroom
* 02_data_analysis.do — Main tables and figures
* ------------------------------------------------------------------------------
* Purpose : Summary statistics, descriptive figures, individual fixed-effects
*           (IDFE) models, Callaway-Sant'Anna (CS DiD) event studies for a
*           first and a second concussion, and heterogeneity by student group.
* Requires: 01_data_cleaning.do
* Input   : Data/Processed Data/regdata.dta
*           Data/raw_data/DXP1027_HCAMP_Table0-...csv  (for contact_baseline)
* Output  : see the map below. Each section can be switched off with the
*           "Section switches" locals further down.
*
*   Section            Output file                              Paper item
*   sumstats_all       tables/sumstats_all.tex                  Table 1
*   sumstats_by_conc   tables/sumstats_concussions.tex          Table 2
*   idfe               tables/idfe.tex                          Table 3
*   cs_did_single      tables/csdid_eventstudy.tex              Table 4
*   cs_did_multiple    tables/csdid_eventstudy2.tex             Table 5
*   heterogeneity      tables/heterogeneity.tex                 Table A1
*   figure1            figures/fig1_cum_conc_dist.png           Figure 1
*   figure2            figures/fig2_gpa_hist.png                Figure 2
*   figure3            figures/fig3_gpa_grade_concussion.png    Figure 3
*   idfe_sameyear      tables/idfe_sameyear_A.tex, _B.tex       supplementary
*   (both CS DiD)      tables/csdid_event_estimates_long.csv    all Table 4-5
*                                                               estimates, long
*                                                               form (used by
*                                                               07 and 11)
*
* CS DiD specification (Tables 4-5):
*   csdid, method(dripw) (doubly robust), not-yet-treated comparisons, SEs
*   clustered by student, universal base period (long2): every coefficient is
*   relative to t-1 = 0.
*   Controls (local baseline_spec): male i.ethnicity ELLStatus_bl SPEDStatus_bl
*     econ_disadvantaged gr10 gr11
*   - gr10 / gr11 = grade-level indicators (9th omitted). csdid takes
*     covariates from the base year t-1, so they are pre-treatment. They
*     adjust for treated students being older than their not-yet-treated
*     comparisons in any given year.
*   - ELLStatus_bl / SPEDStatus_bl = ELL / SPED status in the student's first
*     observed school year, held fixed (built in 01_data_cleaning.do).
*   - BirthYear is not a control: it nearly predicts treatment timing within
*     each cohort comparison, which breaks propensity-score overlap.
*   contact_baseline (1 if the sport on the student's first HCAMP record is
*   high-contact) is built below but is not a baseline control; it enters
*   only as a robustness check in 06_robustness_csdid.do.
*
* IDFE (Table 3) and heterogeneity (Table A1) control for baseline ELL / SPED
* status and economic disadvantage. In IDFE the baseline ELL / SPED controls
* are time-invariant, so the student fixed effects absorb them. Table A1 uses
* same-year concussions (sy_concussions, year t).
*
* Figure 4 is made by 03_fig4_treatment_timing.do.
* ==============================================================================

* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"

* --- Helper: esttab escapes "_" as "\_" everywhere, including inside
*     \label{} and \ref{}. This restores tab:<file name> in both, for any
*     table in `dir' or in tables/, so labels and cross-references in the
*     table notes match. ---
cap program drop fix_tex_labels
program fix_tex_labels
	args dir
	local files : dir "`dir'" files "*.tex"
	local reffiles : dir "tables" files "*.tex"
	local targets : list files | reffiles
	tempfile tmp
	foreach f of local files {
		foreach t of local targets {
			local lbl = subinstr("`t'", ".tex", "", 1)
			if strpos("`lbl'", "_") == 0 continue
			local esc = subinstr("`lbl'", "_", "\BS_", .)
			foreach k in label ref {
				qui filefilter "`dir'/`f'" "`tmp'", from("`k'{tab:`esc'}") to("`k'{tab:`lbl'}") replace
				if r(occurrences) > 0 qui copy "`tmp'" "`dir'/`f'", replace
			}
		}
	}
end
cap mkdir "tables"
cap mkdir "figures"

* --- SETUP 1: contact_baseline = 1 if the sport on the student's first HCAMP
*     record is high-contact (football, wrestling, martial arts, soccer,
*     basketball, cheerleading, water polo, rugby, boxing). Saved to a
*     tempfile and merged into the Table 4-5 samples; not part of
*     baseline_spec. ---
import delimited "Data/raw_data/DXP1027_HCAMP_Table0-Matched Participant Data_2010-2024.csv", clear
destring sy research_id, replace ignore("Skipped") force
drop if research_id == . | sy == .
format research_id %15.0f
gen strL tdc = strtrim(testdate)
gen int yy = real(ustrregexs(3)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen byte mm = real(ustrregexs(1)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
gen byte dd = real(ustrregexs(2)) if ustrregexm(tdc, "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{2,4})$")
replace yy = yy + 2000 if yy < 60
gen int tdate = mdy(mm, dd, yy)
bysort research_id (tdate): keep if _n == 1
gen str40 first_sport = strtrim(usercurrentsport)
local hc_list `""Wrestling", "Martial Arts", "Soccer", "Basketball", "Cheerleading", "Water Polo", "Rugby", "Boxing""'
gen byte contact_baseline = inlist(first_sport, `hc_list') | strpos(first_sport, "Football") == 1
label var contact_baseline "Contact sport at first HCAMP record"
keep research_id contact_baseline
tempfile contact
save `contact'

* --- SETUP 2: open a postfile; the CS DiD sections add every event-time
*     estimate to it -> tables/csdid_event_estimates_long.csv (end of file) ---
tempname pf
postfile `pf' str3 treat str12 outcome str10 coef double(b se) long(N N_unique) ///
    using "tables/csdid_event_estimates_long.dta", replace

local baseline_spec male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged gr10 gr11


* --- Section switches: 1 = run, 0 = skip (see the map in the header) ---
local sumstats_all = 1      // Table 1
local figure1 = 1           // Figure 1
local figure2 = 1           // Figure 2
local figure3 = 1           // Figure 3
local sumstats_by_conc = 1  // Table 2
local cs_did_single = 1     // Table 4
local cs_did_multiple = 1   // Table 5
local idfe = 1              // Table 3 (lagged concussions)
local idfe_sameyear = 1     // supplementary: same-year concussions
local heterogeneity = 1     // Table A1


* -----------------------------------------------------------------------
* TABLE 1: Overall summary statistics  -> tables/sumstats_all.tex
* -----------------------------------------------------------------------
if `sumstats_all' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* --- Grade level indicators ---
	gen grade9  = (GradeLevel == 9)
	gen grade10 = (GradeLevel == 10)
	gen grade11 = (GradeLevel == 11)
	gen grade12 = (GradeLevel == 12)
	label var grade9  "9th Grade"
	label var grade10 "10th Grade"
	label var grade11 "11th Grade"
	label var grade12 "12th Grade"

	* --- Labels ---
	label var asian           "Asian"
	label var filipino        "Filipino"
	label var nativehawaiian  "Native Hawaiian"
	label var other           "Other"
	label var pacificislander "Pacific Islander"
	label var white           "White"
	label var school_days     "School days (year)"
	label var days_absent     "Days absent (year)"
	label var offense         "Total behavioral offenses (Class A + Class B)"
	label var cumulative_gpa  "Cumulative GPA"
	label var annual_gpa      "Core GPA"

	* --- Count unique students ---
	bysort research_id: gen byte tag_t1 = (_n == 1)
	count if tag_t1
	local n_unique_t1 = r(N)
	drop tag_t1

	local varlist_t1 sy_concussions cum_concussions ///
		age male econ_disadvantaged SPEDStatus ELLStatus ///
		asian filipino nativehawaiian other pacificislander white ///
		Wrestling Volleyball track_field martial_arts Tennis Swimming ///
		Softball Soccer Paddling Football Cheerleading Basketball Baseball ///
		grade9 grade10 grade11 grade12 ///
		annual_gpa math_gpa eng_gpa sci_gpa cumulative_gpa ///
		days_absent school_days offense

	eststo clear
	eststo t1: quietly estpost summarize `varlist_t1', detail
	estadd scalar students = `n_unique_t1': t1

	esttab t1 using "tables/sumstats_all.tex", replace ///
		nonotes postfoot("\bottomrule" "\end{tabular}" ///
		"\begin{minipage}{0.95\textwidth}\footnotesize" ///
		"Notes: The unit of observation is the student-school year. The sample is all students in grades 9--12 in school years 2010--11 through 2023--24. Concussions are recorded by HCAMP; each Post-Injury 1 test counts as one concussion. Cumulative concussions count all concussions up to and including the current school year. Age is the school year minus birth year. Economic disadvantage, special education, and English language learner status are measured each school year. Sports participation indicators equal one if the sport is listed on the student's earliest HCAMP test in that school year and zero otherwise, including years with no HCAMP test. GPA measures are on a 4.0 scale; core GPA is the average across English, math, and science courses, and cumulative GPA is the same average over all school years to date. Days absent and school days are per school year. Behavioral offenses are the number of Class A and Class B offenses in the school year." ///
		"\end{minipage}" "\end{table}") ///
		title("Summary Statistics\label{tab:sumstats_all}") ///
		cells("mean(fmt(3)) sd(fmt(3)) min(fmt(0)) max(fmt(0))") ///
		collabels("Mean" "SD" "Min" "Max") ///
		label nonumber nomtitle ///
		stats(N students, labels("Observations" "Unique students (N)") fmt(%9.0f)) ///
		booktabs ///
		refcat( ///
			sy_concussions   "\addlinespace \textbf{Concussion variables}" ///
			age              "\addlinespace \textbf{Student Demographics}" ///
			Wrestling        "\addlinespace \textbf{Sports participation}" ///
			grade9           "\addlinespace \textbf{Academic variables}" ///
			days_absent      "\addlinespace \textbf{Behavioral variables}" ///
			, nolabel )

}


* -----------------------------------------------------------------------
* FIGURE 1: Distribution of cumulative concussions  -> figures/fig1_cum_conc_dist.png
* -----------------------------------------------------------------------
if `figure1' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* Collapse to student level using maximum (final) cumulative concussions
	bysort research_id: egen max_cum = max(cum_concussions)
	bysort research_id: keep if _n == 1

	* Bin: 0, 1, 2, 3+
	gen cumconc_bin = .
	replace cumconc_bin = 1 if max_cum == 0
	replace cumconc_bin = 2 if max_cum == 1
	replace cumconc_bin = 3 if max_cum == 2
	replace cumconc_bin = 4 if max_cum >= 3 & !missing(max_cum)

	label define cumconc_lbl 1 "0" 2 "1" 3 "2" 4 "3+"
	label values cumconc_bin cumconc_lbl

	* Top panel: full sample
	histogram cumconc_bin, discrete percent ///
		barwidth(0.7) ///
		fcolor(navy%35) lcolor(navy) lwidth(vthin) ///
		xlabel(1 "0" 2 "1" 3 "2" 4 "3+", labsize(medlarge)) ///
		xtitle("Cumulative concussions (Full Sample)") ///
		ytitle("Percent") ///
		graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
		name(hist_all, replace)

	* Bottom panel: concussed students only
	histogram cumconc_bin if max_cum > 0, discrete percent ///
		barwidth(0.7) ///
		fcolor(navy%35) lcolor(navy) lwidth(vthin) ///
		xlabel(2 "1" 3 "2" 4 "3+", labsize(medlarge)) ///
		xtitle("Cumulative concussions (Concussed Students)") ///
		ytitle("Percent") ///
		graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
		name(hist_concussed, replace)

	* Combine vertically
	graph combine hist_all hist_concussed, cols(1) ///
		graphregion(color(white)) ///
		xsize(5) ysize(7) ///
		name(hist_combined, replace)

	cap mkdir "figures"
	graph export "figures/fig1_cum_conc_dist.png", as(png) replace

}


* -----------------------------------------------------------------------
* FIGURE 2: 9th-grade core and math GPA, never vs. eventually concussed
*           -> figures/fig2_gpa_hist.png
* -----------------------------------------------------------------------
if `figure2' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	local w = 0.25

	* Panel (a): 9th-grade core GPA (top-coded at 4.0)
	preserve
	keep if GradeLevel == 9 & !missing(annual_gpa)
	replace annual_gpa = 4 if annual_gpa > 4 & !missing(annual_gpa)

	twoway ///
		(histogram annual_gpa if ever_treated == 0, percent width(`w') start(0) ///
			fcolor(navy%35) lcolor(navy) lwidth(vthin)) ///
		(histogram annual_gpa if ever_treated == 1, percent width(`w') start(0) ///
			fcolor(maroon%35) lcolor(maroon) lwidth(vthin)), ///
		legend(order(1 "Never concussed" 2 "Eventually concussed") ///
			   ring(1) pos(12) cols(2) region(lcolor(none) fcolor(none))) ///
		xtitle("9th-grade core GPA") ///
		ytitle("Percent") ///
		graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
		name(fig2a, replace)
	restore

	* Panel (b): 9th-grade math GPA
	preserve
	keep if GradeLevel == 9 & !missing(math_gpa)

	twoway ///
		(histogram math_gpa if ever_treated == 0, percent width(`w') start(0) ///
			fcolor(navy%35) lcolor(navy) lwidth(vthin)) ///
		(histogram math_gpa if ever_treated == 1, percent width(`w') start(0) ///
			fcolor(maroon%35) lcolor(maroon) lwidth(vthin)), ///
		legend(order(1 "Never concussed" 2 "Eventually concussed") ///
			   ring(1) pos(12) cols(2) region(lcolor(none) fcolor(none))) ///
		xtitle("9th-grade math GPA") ///
		ytitle("Percent") ///
		graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
		name(fig2b, replace)
	restore

	* Combine panels side by side
	graph combine fig2a fig2b, cols(2) ///
		graphregion(color(white)) ///
		xsize(10) ysize(5) ///
		name(fig2_combined, replace)

	cap mkdir "figures"
	graph export "figures/fig2_gpa_hist.png", as(png) replace

}


* -----------------------------------------------------------------------
* FIGURE 3: Core GPA by grade level, concussion status, and sex
*           -> figures/fig3_gpa_grade_concussion.png
*           (never concussed vs. first concussion in 10th grade)
* -----------------------------------------------------------------------
if `figure3' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* Grade-specific concussion totals (broadcast to student level)
	gen conc_grade9  = sy_concussions if GradeLevel == 9
	gen conc_grade10 = sy_concussions if GradeLevel == 10

	bysort research_id: egen total_conc   = total(sy_concussions)
	bysort research_id: egen total_conc9  = total(conc_grade9)
	bysort research_id: egen total_conc10 = total(conc_grade10)

	* Group 1: Never concussed
	* Group 2: First concussion in 10th grade (none in 9th, at least 1 in 10th)
	gen group = .
	replace group = 1 if total_conc == 0
	replace group = 2 if total_conc9 == 0 & total_conc10 >= 1

	keep if inrange(GradeLevel, 9, 12) & !missing(annual_gpa) & !missing(group)

	* Count unique students per group for legend labels
	preserve
		bysort research_id: keep if _n == 1
		count if group == 1 & male == 1
		local n_m_nc = r(N)
		count if group == 2 & male == 1
		local n_m_c  = r(N)
		count if group == 1 & male == 0
		local n_f_nc = r(N)
		count if group == 2 & male == 0
		local n_f_c  = r(N)
	restore

	* Collapse to mean and SE by grade, group, and sex
	collapse (mean) mean_gpa = annual_gpa ///
	         (semean) se_gpa = annual_gpa, ///
	    by(GradeLevel group male)

	* 95% CI
	gen ci_lo = mean_gpa - 1.96 * se_gpa
	gen ci_hi = mean_gpa + 1.96 * se_gpa

	* Offset x positions for side-by-side bars
	gen x_pos = GradeLevel - 0.2 if group == 1
	replace x_pos = GradeLevel + 0.2 if group == 2

	* --- Panel A: Males ---
	twoway ///
	    (bar mean_gpa x_pos if male == 1 & group == 1, ///
	        barwidth(0.35) fcolor(navy%70) lcolor(navy%70)) ///
	    (bar mean_gpa x_pos if male == 1 & group == 2, ///
	        barwidth(0.35) fcolor(maroon%70) lcolor(maroon%70)) ///
	    (rcap ci_lo ci_hi x_pos if male == 1 & group == 1, ///
	        lcolor(navy) lwidth(medium)) ///
	    (rcap ci_lo ci_hi x_pos if male == 1 & group == 2, ///
	        lcolor(maroon) lwidth(medium)), ///
	    xlabel(9 "9th" 10 "10th" 11 "11th" 12 "12th") ///
	    xtitle("Grade Level") ///
	    ytitle("Core GPA") ///
	    legend(order(1 "Never concussed" 2 "First concussion in 10th grade") ///
	           pos(6) cols(2) region(lcolor(none) fcolor(none))) ///
	    title("Males") ///
	    ytitle("Core GPA", margin(medium)) ///
	    yscale(range(2.4 3.2)) ylabel(2.4(0.2)3.2) ///
	    graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
	    name(fig3_male, replace)

	* --- Panel B: Females ---
	twoway ///
	    (bar mean_gpa x_pos if male == 0 & group == 1, ///
	        barwidth(0.35) fcolor(navy%70) lcolor(navy%70)) ///
	    (bar mean_gpa x_pos if male == 0 & group == 2, ///
	        barwidth(0.35) fcolor(maroon%70) lcolor(maroon%70)) ///
	    (rcap ci_lo ci_hi x_pos if male == 0 & group == 1, ///
	        lcolor(navy) lwidth(medium)) ///
	    (rcap ci_lo ci_hi x_pos if male == 0 & group == 2, ///
	        lcolor(maroon) lwidth(medium)), ///
	    xlabel(9 "9th" 10 "10th" 11 "11th" 12 "12th") ///
	    xtitle("Grade Level") ///
	    legend(order(1 "Never concussed" 2 "First concussion in 10th grade") ///
	           pos(6) cols(2) region(lcolor(none) fcolor(none))) ///
	    title("Females") ///
	    ytitle("Core GPA", margin(medium)) ///
	    yscale(range(2.4 3.2)) ylabel(2.4(0.2)3.2) ///
	    graphregion(color(white)) plotregion(color(white)) bgcolor(white) ///
	    name(fig3_female, replace)

	* Combine panels side by side
	graph combine fig3_male fig3_female, cols(2) ///
	    graphregion(color(white)) ///
	    xsize(14) ysize(6) ///
	    name(fig3_combined, replace)

	cap mkdir "figures"
	graph export "figures/fig3_gpa_grade_concussion.png", as(png) replace

}


* -----------------------------------------------------------------------
* TABLE 2: Summary statistics by total concussions
*           -> tables/sumstats_concussions.tex
* -----------------------------------------------------------------------
if `sumstats_by_conc' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* Never-concussed group
	gen never_treated = 0
	replace never_treated = 1 if ever_treated == 0

	* Exactly one concussion over the sample period
	bysort research_id: egen max_cum = max(cum_concussions)
	gen single_concussed = (max_cum == 1)

	* Group: 0 = never concussed, 1 = one concussion, 2 = two or more
	gen conc_group = .
	replace conc_group = 0 if never_treated == 1
	replace conc_group = 1 if single_concussed == 1
	replace conc_group = 2 if ever_treated2 == 1

	label define conc_group 0 "0 Concussions" 1 "1+ Concussion" 2 "2+ Concussions"
	label values conc_group conc_group

	* Variable labels
	label var age                "Age"
	label var male               "Male"
	label var econ_disadvantaged "Economically Disadvantaged"
	label var ELLStatus          "ELL Status"
	label var SPEDStatus         "SPED Status"
	label var Wrestling          "Wrestling"
	label var Volleyball         "Volleyball"
	label var track_field        "Track and Field"
	label var martial_arts       "Martial Arts"
	label var Tennis             "Tennis"
	label var Swimming           "Swimming"
	label var Softball           "Softball"
	label var Soccer             "Soccer"
	label var Paddling           "Paddling"
	label var Football           "Football"
	label var Cheerleading       "Cheerleading"
	label var Basketball         "Basketball"
	label var Baseball           "Baseball"
	label var annual_gpa         "Core GPA"
	label var math_gpa           "Math GPA"
	label var eng_gpa            "English GPA"
	label var sci_gpa            "Science GPA"
	label var AP                 "AP Courseload"
	label var offense            "Behavioral Offense"
	label var days_absent        "Days Absent"

	* Variables shown in the table
	local covars age male econ_disadvantaged ELLStatus SPEDStatus Wrestling Volleyball track_field martial_arts Tennis Swimming Softball Soccer Paddling Football Cheerleading Basketball Baseball annual_gpa math_gpa eng_gpa sci_gpa offense days_absent

	eststo clear
	local stored_ests ""
	forvalues g = 0/2 {

	    * Skip a group with no observations
	    quietly count if conc_group == `g'
	    if r(N) == 0 continue

	    * Number of distinct students in the group
	    egen tag_student = tag(research_id) if conc_group==`g'
	    quietly count if tag_student==1
	    local n_students = r(N)

	    estpost summarize `covars' if conc_group==`g'
	    estadd scalar students = `n_students'

	    eststo g`g'
	    local stored_ests "`stored_ests' g`g'"

	    drop tag_student
	}

	* LaTeX export: mean and SD of each variable, one column group per concussion group
	esttab `stored_ests' using "tables/sumstats_concussions.tex", replace ///
		nonotes postfoot("\bottomrule" "\end{tabular}" ///
		"\begin{minipage}{0.95\textwidth}\footnotesize" ///
		"Notes: Means and standard deviations over student-school years. Students are grouped by their total concussions over the sample period: never concussed, exactly one concussion, or two or more concussions. All school years of a student are included, including years before the first concussion. Variable definitions follow Table~\ref{tab:sumstats_all}." ///
		"\end{minipage}" "\end{table}") ///
		title("Summary Statistics by Total Concussions\label{tab:sumstats_concussions}") ///
		cells("mean(fmt(3)) sd(fmt(3))") ///
		collabels("Mean" "SD") ///
		mgroups("Never Concussed" "One Concussion" "2+ Concussions", ///
			pattern(1 1 1) span ///
			prefix(\multicolumn{@span}{c}{) suffix(}) ///
			erepeat(\cmidrule(lr){@span})) ///
		label nonumber nomtitle ///
		stats(N students, labels("Student-Years" "Unique Students") fmt(%9.0f)) ///
		booktabs ///
		refcat( ///
			age        "\addlinespace \textbf{Student Demographics}" ///
			Wrestling  "\addlinespace \textbf{Sports Participation}" ///
			annual_gpa "\addlinespace \textbf{Academic variables}" ///
			offense    "\addlinespace \textbf{Behavioral variables}" ///
			, nolabel )

}


* -----------------------------------------------------------------------
* TABLE 4: CS DiD — effects of a first concussion  -> tables/csdid_eventstudy.tex
*   Rows: t-2, t-1 (reference = 0), t, t+1, post-treatment average.
* -----------------------------------------------------------------------
if `cs_did_single' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	merge m:1 research_id using `contact', keep(master match)
	replace contact_baseline = 0 if _merge == 1
	drop _merge

	preserve
	keep if ever_treated==1   // smaller dataset, faster csdid

	foreach y in annual_gpa math_gpa eng_gpa sci_gpa offense days_absent {

		* CS DiD event study for outcome `y'
		csdid `y' `baseline_spec' if ever_treated==1, ivar(research_id) time(sy) gvar(g) method(dripw) vce(cluster research_id) long2

		* Count student-year observations (capture from csdid before estat overwrites e(N))
		scalar N1 = e(N)

		estat event, estore(reg_`y')

		estadd scalar N = N1 : reg_`y'

		* Count UNIQUE individuals actually used in estimation
	    egen tag_id = tag(research_id) if e(sample)
	    count if tag_id
	    scalar N_unique = r(N)

	    * Add scalar to stored estimation
	    estadd scalar N_unique = N_unique : reg_`y'

	    * Clean up temporary variable
	    drop tag_id

	    * save event-study estimates in long form
	    est restore reg_`y'
	    matrix B = e(b)
	    matrix V = e(V)
	    local names : colnames B
	    local k = 0
	    foreach c of local names {
	        local ++k
	        post `pf' ("g") ("`y'") ("`c'") (B[1,`k']) (sqrt(V[`k',`k'])) (N1) (N_unique)
	    }


	}

	restore

	esttab reg_annual_gpa reg_math_gpa reg_eng_gpa reg_sci_gpa reg_offense reg_days_absent using "tables/csdid_eventstudy.tex", replace ///
	    booktabs se label ///
	    b(%9.3f) se(%9.3f) ///
	    mtitles("GPA" "Math GPA" "Eng GPA" "Sci GPA" "Behavior Offense" "Days Absent" ) ///
		title("Effects of a First Concussion on Academic and Behavioral Outcomes (t-1 = 0)\label{tab:csdid_eventstudy}") ///
		coeflabel( ///
			Pre_avg		"Pre-Treatment Avg" ///
	        Post_avg    "Post-Treatment Avg" ///
			Tm2			"t-2" ///
	        Tm1         "t–1" ///
	        Tp0         "t" ///
	        Tp1         "t+1" ///
			Tp2			"t+2" ///
	    ) ///
		drop(Pre_avg) order(Tm2 Tp0 Tp1 Post_avg) ///
		refcat(Tp0 "t-1 (reference)", label("0")) ///
		stats(N N_unique, labels("Student-Years" "Unique Students") fmt(%9.0f)) ///
	    star(* 0.10 ** 0.05 *** 0.01) ///
		nonotes postfoot("\bottomrule" "\end{tabular}" ///
		"\begin{minipage}{0.95\textwidth}\footnotesize" ///
		"Notes: Callaway--Sant'Anna event-study estimates (doubly robust, universal base period \$t-1\$). The sample is students with at least one concussion. Treatment timing is the school year of the student's first concussion; comparison students are not-yet-treated students, whose first concussion occurs in a later year. Controls: male, race/ethnicity indicators, English language learner and special education status in the student's first observed school year, economic disadvantage, and grade-level indicators (10th and 11th grade; 9th grade omitted). Time-varying controls are measured in the base year \$t-1\$, before treatment. GPA outcomes are on a 4.0 scale; GPA is the annual average across English, math, and science courses. Behavior Offense is the number of Class A and Class B offenses in the school year. Post-Treatment Avg is the average of the \$t\$ and \$t+1\$ estimates. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." ///
		"\end{minipage}" "\end{table}")

}



* -----------------------------------------------------------------------
* TABLE 5: CS DiD — effects of a second concussion  -> tables/csdid_eventstudy2.tex
*   Rows: t-2, t-1 (reference = 0), t, t+1, post-treatment average.
* -----------------------------------------------------------------------
if `cs_did_multiple' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	merge m:1 research_id using `contact', keep(master match)
	replace contact_baseline = 0 if _merge == 1
	drop _merge

	preserve
	keep if ever_treated2 == 1

	foreach y in annual_gpa math_gpa eng_gpa sci_gpa offense days_absent {

		* CS DiD event study for outcome `y'
		csdid `y' `baseline_spec' if ever_treated2==1, ivar(research_id) time(sy) gvar(g2) method(dripw) vce(cluster research_id) long2

		* Count student-year observations (capture from csdid before estat overwrites e(N))
		scalar N1 = e(N)

		estat event, estore(reg_`y')

		estadd scalar N = N1 : reg_`y'

		* Count UNIQUE individuals actually used in estimation
	    egen tag_id = tag(research_id) if e(sample)
	    count if tag_id
	    scalar N_unique = r(N)

	    * Add scalar to stored estimation
	    estadd scalar N_unique = N_unique : reg_`y'

	    * Clean up temporary variable
	    drop tag_id

	    * save event-study estimates in long form
	    est restore reg_`y'
	    matrix B = e(b)
	    matrix V = e(V)
	    local names : colnames B
	    local k = 0
	    foreach c of local names {
	        local ++k
	        post `pf' ("g2") ("`y'") ("`c'") (B[1,`k']) (sqrt(V[`k',`k'])) (N1) (N_unique)
	    }

	}

	restore

	esttab reg_annual_gpa reg_math_gpa reg_eng_gpa reg_sci_gpa reg_offense reg_days_absent using "tables/csdid_eventstudy2.tex", replace ///
	    booktabs se label ///
	    b(%9.3f) se(%9.3f) ///
	    mtitles("GPA" "Math GPA" "Eng GPA" "Sci GPA" "Behavior Offense" "Days Absent" ) ///
		title("Effects of Multiple Concussions on Academic and Behavioral Outcomes (t-1 = 0)\label{tab:csdid_eventstudy2}") ///
		coeflabel( ///
			Pre_avg		"Pre-Treatment Avg" ///
	        Post_avg    "Post-Treatment Avg" ///
			Tm2			"t-2" ///
	        Tm1         "t–1" ///
	        Tp0         "t" ///
	        Tp1         "t+1" ///
			Tp2			"t+2" ///
	    ) ///
		drop(Pre_avg) order(Tm2 Tp0 Tp1 Post_avg) ///
		refcat(Tp0 "t-1 (reference)", label("0")) ///
		stats(N N_unique, labels("Student-Years" "Unique Students") fmt(%9.0f)) ///
	    star(* 0.10 ** 0.05 *** 0.01) ///
		nonotes postfoot("\bottomrule" "\end{tabular}" ///
		"\begin{minipage}{0.95\textwidth}\footnotesize" ///
		"Notes: Callaway--Sant'Anna event-study estimates (doubly robust, universal base period \$t-1\$). The sample is students with at least two concussions. Treatment timing is the school year of the student's second concussion; comparison students are not-yet-treated students, whose second concussion occurs in a later year. Controls: male, race/ethnicity indicators, English language learner and special education status in the student's first observed school year, economic disadvantage, and grade-level indicators (10th and 11th grade; 9th grade omitted). Time-varying controls are measured in the base year \$t-1\$, before treatment. GPA outcomes are on a 4.0 scale; GPA is the annual average across English, math, and science courses. Behavior Offense is the number of Class A and Class B offenses in the school year. Post-Treatment Avg is the average of the \$t\$ and \$t+1\$ estimates. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." ///
		"\end{minipage}" "\end{table}")

}


* -----------------------------------------------------------------------
* TABLE 3: Individual fixed effects (IDFE), lagged concussions  -> tables/idfe.tex
* -----------------------------------------------------------------------
if `idfe' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* One regression per outcome
	eststo clear

	foreach var in annual_gpa math_gpa eng_gpa sci_gpa offense days_absent {

	eststo: reghdfe `var' sy_conc_lag  i.GradeLevel  ELLStatus_bl SPEDStatus_bl econ_disadvantaged, absorb(SCHOOL_CODE sy research_id) vce(cluster research_id)

	}

	esttab using "tables/idfe.tex", replace ///
		nonotes postfoot("\bottomrule" "\end{tabular}" ///
		"\begin{minipage}{0.95\textwidth}\footnotesize" ///
		"Notes: OLS estimates with student, school, and school-year fixed effects. School Year Concussions (t-1) is the number of concussions in the previous school year, so the sample is student-school years with a record in the previous school year. All models also control for grade-level indicators, economic disadvantage (current school year), and English language learner and special education status in the student's first observed school year; the student fixed effects absorb the baseline ELL and special education indicators. Behavior Offense is the number of Class A and Class B offenses; GPA outcomes are on a 4.0 scale. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." ///
		"\end{minipage}" "\end{table}") ///
    booktabs se label ///
    b(%9.3f) se(%9.3f) ///
	mtitle("GPA" "Math GPA" "Eng GPA" "Sci GPA" "Behavior Offense" "Days Absent") ///
	keep(sy_conc_lag econ_disadvantaged) ///
	title("Effect of Lagged School Year Concussions on Academic and Behavioral Outcomes: Individual Fixed Effects Model\label{tab:idfe}") ///
	coeflabel( ///
		sy_conc_lag			"School Year Concussions (t-1)" ///
		econ_disadvantaged		"Economic Disadvantage" ///
		) ///
	stats(N, labels("Student-Years") fmt(%9.0f)) ///
    star(* 0.10 ** 0.05 *** 0.01)

}


* -----------------------------------------------------------------------
* SUPPLEMENTARY: IDFE with same-year concussions
*   -> tables/idfe_sameyear_A.tex (same-year only), idfe_sameyear_B.tex (t and t-1)
* -----------------------------------------------------------------------
* With the school year aligned to P-20, a concussion in school year t falls
* inside the year whose grades are measured in t. Panel A uses same-year
* concussions; Panel B adds the lag so both are estimated together.
* Specification otherwise identical to Table 3.
if `idfe_sameyear' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	local idfe_ctrls i.GradeLevel ELLStatus_bl SPEDStatus_bl econ_disadvantaged

	eststo clear
	foreach var in annual_gpa math_gpa eng_gpa sci_gpa offense days_absent {
		eststo A_`var': reghdfe `var' sy_concussions `idfe_ctrls', absorb(SCHOOL_CODE sy research_id) vce(cluster research_id)
		eststo B_`var': reghdfe `var' sy_concussions sy_conc_lag `idfe_ctrls', absorb(SCHOOL_CODE sy research_id) vce(cluster research_id)
	}

	foreach p in A B {
		if "`p'" == "A" local ttl "Same-Year Concussions: Individual Fixed Effects Model"
		if "`p'" == "B" local ttl "Same-Year and Lagged Concussions: Individual Fixed Effects Model"
		if "`p'" == "A" local nt "Notes: OLS estimates with student, school, and school-year fixed effects. School Year Concussions (t) is the number of concussions in the current school year. Controls are those of Table~\ref{tab:idfe}: grade-level indicators, economic disadvantage (current school year), and English language learner and special education status in the student's first observed school year (absorbed by the student fixed effects). Behavior Offense is the number of Class A and Class B offenses; GPA outcomes are on a 4.0 scale. Standard errors clustered by student in parentheses. \sym{*} \(p<0.10\), \sym{**} \(p<0.05\), \sym{***} \(p<0.01\)."
		if "`p'" == "B" local nt "Notes: OLS estimates with student, school, and school-year fixed effects. School Year Concussions (t) and (t-1) are the numbers of concussions in the current and previous school years, estimated jointly; the sample is student-school years with a record in the previous school year. Controls are those of Table~\ref{tab:idfe}: grade-level indicators, economic disadvantage (current school year), and English language learner and special education status in the student's first observed school year (absorbed by the student fixed effects). Behavior Offense is the number of Class A and Class B offenses; GPA outcomes are on a 4.0 scale. Standard errors clustered by student in parentheses. \sym{*} \(p<0.10\), \sym{**} \(p<0.05\), \sym{***} \(p<0.01\)."
		esttab `p'_annual_gpa `p'_math_gpa `p'_eng_gpa `p'_sci_gpa `p'_offense `p'_days_absent ///
			using "tables/idfe_sameyear_`p'.tex", replace ///
			nonotes postfoot("\bottomrule" "\end{tabular}" ///
			"\begin{minipage}{0.95\textwidth}\footnotesize" ///
			"`nt'" ///
			"\end{minipage}" "\end{table}") ///
			booktabs se label b(%9.3f) se(%9.3f) ///
			mtitle("GPA" "Math GPA" "Eng GPA" "Sci GPA" "Behavior Offense" "Days Absent") ///
			keep(sy_concussions `=cond("`p'"=="B","sy_conc_lag","")') ///
			title("`ttl'\label{tab:idfe_sameyear_`p'}") ///
			coeflabel(sy_concussions "School Year Concussions (t)" ///
			          sy_conc_lag    "School Year Concussions (t-1)") ///
			stats(N, labels("Student-Years") fmt(%9.0f)) ///
			star(* 0.10 ** 0.05 *** 0.01)
	}

}


* -----------------------------------------------------------------------
* TABLE A1: Heterogeneous effects of concussions  -> tables/heterogeneity.tex
* -----------------------------------------------------------------------
if `heterogeneity' == 1 {

	use "Data/Processed Data/regdata.dta", clear

	* One column per interacted characteristic
	eststo clear

	* Col 1: Male x Concussions (t)
	eststo m1: reghdfe annual_gpa c.sy_concussions##i.male ///
	    i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged ///
	    , absorb(SCHOOL_CODE##sy) vce(cluster research_id)

	* Col 2: Econ. Disadv. x Concussions (t)
	eststo m2: reghdfe annual_gpa c.sy_concussions##i.econ_disadvantaged ///
	    male i.ethnicity ELLStatus_bl SPEDStatus_bl ///
	    , absorb(SCHOOL_CODE##sy) vce(cluster research_id)

	* Col 3: ELL x Concussions (t)
	eststo m3: reghdfe annual_gpa c.sy_concussions##i.ELLStatus ///
	    male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged ///
	    , absorb(SCHOOL_CODE##sy) vce(cluster research_id)

	* Col 4: SPED x Concussions (t)
	eststo m4: reghdfe annual_gpa c.sy_concussions##i.SPEDStatus ///
	    male i.ethnicity ELLStatus_bl SPEDStatus_bl econ_disadvantaged ///
	    , absorb(SCHOOL_CODE##sy) vce(cluster research_id)

	*------------------------------------------------------------
	* Export LaTeX: interaction terms and main effects
	*------------------------------------------------------------
	esttab m1 m2 m3 m4 using "tables/heterogeneity.tex", replace ///
	    postfoot("\hline\hline" "\end{tabular}" ///
	    "\begin{minipage}{0.95\textwidth}\footnotesize" ///
	    "Notes: OLS estimates with school-by-school-year fixed effects. The outcome is core GPA (4.0 scale; average across English, math, and science courses). Each column interacts the number of concussions in the current school year with the characteristic in the column heading; all characteristics in the interactions are measured in the current school year. All models control for male, race/ethnicity indicators, economic disadvantage (current school year), and English language learner and special education status in the student's first observed school year. The sample is all student-school years in grades 9--12. Standard errors clustered by student in parentheses. \sym{*} \$p<0.10\$, \sym{**} \$p<0.05\$, \sym{***} \$p<0.01\$." ///
	    "\end{minipage}" "\end{table}") ///
	    b(%9.3f) se(%9.3f) ///
	    star(* 0.10 ** 0.05 *** 0.01) ///
	    compress nonotes ///
	    mtitle("Male" "Econ. Disadv." "ELL" "SPED") ///
	    title("Heterogeneous Effects of Same-Year Concussions on Core GPA\label{tab:heterogeneity}") ///
	    keep( ///
	        sy_concussions ///
	        1.male 1.econ_disadvantaged 1.ELLStatus 1.SPEDStatus ///
	        1.male#c.sy_concussions ///
	        1.econ_disadvantaged#c.sy_concussions ///
	        1.ELLStatus#c.sy_concussions ///
	        1.SPEDStatus#c.sy_concussions ///
	    ) ///
	    varlabels( ///
	        sy_concussions "Concussions (t)" ///
	        1.male "Male" ///
	        1.econ_disadvantaged "Economically Disadvantaged" ///
	        1.ELLStatus "English Language Learner" ///
	        1.SPEDStatus "Special Education" ///
	        1.male#c.sy_concussions "Male $\times$ Concussions (t)" ///
	        1.econ_disadvantaged#c.sy_concussions "Economically Disadvantaged $\times$ Concussions (t)" ///
	        1.ELLStatus#c.sy_concussions "English Language Learner $\times$ Concussions (t)" ///
	        1.SPEDStatus#c.sy_concussions "Special Education $\times$ Concussions (t)" ///
	    ) ///
	    stats(N, fmt(%9.0f) label("Student-Years"))

}


* -----------------------------------------------------------------------
* Close the postfile -> tables/csdid_event_estimates_long.csv (Tables 4-5 estimates)
* -----------------------------------------------------------------------
postclose `pf'
use "tables/csdid_event_estimates_long.dta", clear
export delimited using "tables/csdid_event_estimates_long.csv", replace

* Fix \label{tab:...} underscores in every table written above
fix_tex_labels "tables"
