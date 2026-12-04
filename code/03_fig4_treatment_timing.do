* ==============================================================================
* Concussions in the Classroom
* 03_fig4_treatment_timing.do — Figure 4: treatment-timing / identification diagram
* ------------------------------------------------------------------------------
* Purpose : Draws a schematic of the Callaway-Sant'Anna design. Each cell is one
*            grade-year of a student's high-school career, labelled with its event
*            time and shaded by its role in the estimator (csdid, not-yet-treated
*            comparisons, universal base period t-1 = 0):
*              navy         estimated effect (t, t+1)
*              orange       pre-trend test (t-2)
*              white/navy   reference year (t-1 = 0)
*              light grey   observed but not used (t-3, t+2), or excluded
*            Cells at t = 0 are labelled "1st concussion" / "2nd concussion".
*            Panel A: first concussion, by grade of first concussion.
*            Panel B: second concussion, by grades of the first and second
*            concussion (event time is measured from the second concussion).
* Requires: none (the diagram is schematic, assumes normal grade progression,
*           and does not read any data)
* Input   : none
* Output  : figures/fig4_treatment_timing.png  (Figure 4)
* ==============================================================================


clear all
set more off
* Project root: set in 00_master.do (see README). To run this script on its
* own, first run:  global root "/path/to/project"
if `"$root"' == "" {
    display as error "Set the project root first:  global root " `"""' "/path/to/project" `"""'
    exit 198
}
cd "$root"
cap mkdir "figures"

* Role codes used in the cell data below:
*   1 estimated effect, 2 pre-trend test, 3 reference year, 4 observed but not used,
*   5 excluded (always treated)
*   Always-treated students are treated in their first observed grade (grade 9), so
*   they have no t-1 reference year. Students are observed for at most four years,
*   so no not-yet-treated comparison exists at t-3 or t+2.

* --- Helper: draw one panel ---
* Uses the data in memory (variables: y x role lab sub). Cells are rectangles
* (rbar); the event-time label is centred, with the concussion label (sub)
* underneath when present.
capture program drop draw_panel
program define draw_panel
    syntax , name(string) title(string) xlab(string asis) ylab(string asis) ///
        ytitle(string) xrange(string) yrange(string)
    local c_est  "31 56 100"
    local c_pre  "230 120 40"
    local c_nu   "225 225 225"
    gen lo = y - 0.40
    gen hi = y + 0.40
    gen ylab_y = cond(sub != "", y + 0.14, y)
    gen ysub_y = y - 0.17
    local bw barwidth(0.88)
    local lb msymbol(none) mlabel(lab) mlabposition(0) mlabsize(small)
    local sb msymbol(none) mlabel(sub) mlabposition(0) mlabsize(vsmall)
    twoway ///
        (rbar lo hi x if role == 1, `bw' fcolor("`c_est'") lcolor("`c_est'")) ///
        (rbar lo hi x if role == 2, `bw' fcolor("`c_pre'") lcolor("`c_pre'")) ///
        (rbar lo hi x if role == 3, `bw' fcolor(white) lcolor("`c_est'") lwidth(medthick)) ///
        (rbar lo hi x if inlist(role, 4, 5), `bw' fcolor("`c_nu'") lcolor("`c_nu'")) ///
        (scatter ylab_y x if inlist(role, 1, 2), `lb' mlabcolor(white)) ///
        (scatter ylab_y x if role == 3, `lb' mlabcolor("`c_est'")) ///
        (scatter ylab_y x if role == 4, `lb' mlabcolor(gs7)) ///
        (scatter ylab_y x if role == 5, `lb' mlabcolor(gs11)) ///
        (scatter ysub_y x if sub != "" & inlist(role, 1, 2), `sb' mlabcolor(white)) ///
        (scatter ysub_y x if sub != "" & role == 3, `sb' mlabcolor("`c_est'")) ///
        (scatter ysub_y x if sub != "" & inlist(role, 4, 5), `sb' mlabcolor(gs9)), ///
        title(`"`title'"', size(medsmall) position(11) color(black)) ///
        xlabel(`xlab', noticks labsize(small)) ///
        ylabel(`ylab', angle(0) noticks nogrid labsize(small)) ///
        xscale(range(`xrange') noline) yscale(range(`yrange') noline) ///
        xtitle("") ytitle(`"`ytitle'"', size(small)) legend(off) ///
        graphregion(color(white) margin(small)) plotregion(color(white)) name(`name', replace)
end

* --- Panel A: first concussion ---
clear
input y x role str14 lab str20 sub
4  9 5 "t"       "1st concussion"
4 10 5 "t+1"     ""
4 11 5 "t+2"     ""
4 12 5 "t+3"     ""
3  9 3 "t−1 = 0" ""
3 10 1 "t"       "1st concussion"
3 11 1 "t+1"     ""
3 12 4 "t+2"     ""
2  9 2 "t−2"     ""
2 10 3 "t−1 = 0" ""
2 11 1 "t"       "1st concussion"
2 12 1 "t+1"     ""
1  9 4 "t−3"     ""
1 10 2 "t−2"     ""
1 11 3 "t−1 = 0" ""
1 12 1 "t"       "1st concussion"
end
draw_panel, name(pA) title("A. First concussion") ytitle("Grade of 1st concussion") ///
    xlab(9 "Grade 9" 10 "Grade 10" 11 "Grade 11" 12 "Grade 12") ///
    ylab(4 "G9 (excluded)" 3 "G10" 2 "G11" 1 "G12") ///
    xrange(8.5 12.5) yrange(0.5 4.5)

* --- Panel B: second concussion (event time relative to the 2nd concussion) ---
clear
input y x role str14 lab str20 sub
5  9 5 "t"       "1st + 2nd"
5 10 5 "t+1"     ""
5 11 5 "t+2"     ""
5 12 5 "t+3"     ""
4  9 3 "t−1 = 0" "1st concussion"
4 10 1 "t"       "2nd concussion"
4 11 1 "t+1"     ""
4 12 4 "t+2"     ""
3  9 2 "t−2"     "1st concussion"
3 10 3 "t−1 = 0" ""
3 11 1 "t"       "2nd concussion"
3 12 1 "t+1"     ""
2  9 2 "t−2"     ""
2 10 3 "t−1 = 0" "1st concussion"
2 11 1 "t"       "2nd concussion"
2 12 1 "t+1"     ""
1  9 4 "t−3"     ""
1 10 2 "t−2"     ""
1 11 3 "t−1 = 0" "1st concussion"
1 12 1 "t"       "2nd concussion"
end
draw_panel, name(pB) title("B. Second concussion (event time from the 2nd)") ///
    ytitle("Grades of 1st and 2nd concussion") ///
    xlab(9 "Grade 9" 10 "Grade 10" 11 "Grade 11" 12 "Grade 12") ///
    ylab(5 "Both in G9 (excluded)" 4 "1st G9, 2nd G10" 3 "1st G9, 2nd G11" ///
         2 "1st G10, 2nd G11" 1 "1st G11, 2nd G12") ///
    xrange(8.5 12.5) yrange(0.5 5.5)

* --- Legend panel (shared) ---
clear
input y x role
1 1   1
1 2.5 2
1 4.0 3
1 5.9 4
end
gen str40 txt = ""
replace txt = "Estimated effect"     if role == 1
replace txt = "Pre-trend test"       if role == 2
replace txt = "Reference year (= 0)" if role == 3
replace txt = "Not used / excluded"  if role == 4
gen tx = x + 0.1
gen lo = y - 0.5
gen hi = y + 0.5
graph twoway ///
    (rbar lo hi x if role == 1, barwidth(0.15) fcolor("31 56 100") lcolor("31 56 100")) ///
    (rbar lo hi x if role == 2, barwidth(0.15) fcolor("230 120 40") lcolor("230 120 40")) ///
    (rbar lo hi x if role == 3, barwidth(0.15) fcolor(white) lcolor("31 56 100") lwidth(medthick)) ///
    (rbar lo hi x if role == 4, barwidth(0.15) fcolor("225 225 225") lcolor("225 225 225")) ///
    (scatter y tx, msymbol(none) mlabel(txt) mlabposition(3) mlabsize(small) mlabcolor(black)), ///
    xscale(range(0.8 7.6) off) yscale(range(0 2) off) ylabel(, nogrid) legend(off) ///
    graphregion(color(white) margin(small)) plotregion(color(white)) ///
    fysize(10) name(pL, replace)
* --- Combine panels and export ---
graph combine pA pB pL, cols(1) imargin(small) xsize(9) ysize(10) graphregion(color(white))
graph export "figures/fig4_treatment_timing.png", replace width(3000)
