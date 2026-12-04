* ==============================================================================
* Concussions in the Classroom
* 00_master.do — Run the full pipeline
* ------------------------------------------------------------------------------
* Purpose : Sets the project root and runs every script in order. To run a
*           single script instead, set the global root (line below) in your
*           Stata session first; each script stops with an error if it is not
*           set.
* Requires: Stata 16 or later (results produced with Stata 17 MP) and the
*           packages installed below.
* ==============================================================================

* --- 1. Set this to the folder that contains code/ and Data/ ---
global root "/path/to/project"

* --- 2. Required packages (uncomment to install) ---
* ssc install reghdfe
* ssc install ftools
* ssc install csdid
* ssc install drdid
* ssc install estout

* --- 3. Run ---
cd "$root"
do "code/01_data_cleaning.do"           // analysis panel
do "code/02_data_analysis.do"           // Tables 1-5, A1; Figures 1-3 (slowest step)
do "code/03_fig4_treatment_timing.do"   // Figure 4
do "code/04_robustness_semester.do"     // supplementary
do "code/05_attrition.do"               // supplementary
do "code/06_robustness_csdid.do"        // Table 6, A2, A3
do "code/07_eventstudy_annual_gpa.do"   // supplementary
do "code/08_course_counts.do"           // input to Table 7
do "code/09_course_difficulty.do"       // input to Table 7
do "code/10_course_taking_table.do"     // Table 7
do "code/11_eventstudy_all_outcomes.do" // Figures 5-6
