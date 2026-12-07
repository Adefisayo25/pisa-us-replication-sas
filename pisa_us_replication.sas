/*============================================================================
  PISA 2022 United States: Replicating OECD Published Results in SAS
  Author : Ojo Adefisayo Simon (Ade)
  Data   : OECD PISA 2022 student file, United States (CNT = USA)
  Purpose: Reproduce headline OECD figures for the US using the correct
           survey method: 10 plausible values combined with Rubin's rules,
           and Fay's Balanced Repeated Replication (BRR) with the 80
           replicate weights (Fay factor k = 0.5).

  How to run (SAS OnDemand for Academics or desktop SAS):
    1. Upload PISA2022_USA_ALL_VARIABLES.xlsx to a folder.
    2. Change the %LET PATH line below to that folder.
    3. Run the whole program. Results go to the Results window and to
       output/US_replication_results.xlsx inside the same folder.
============================================================================*/

/*---------------------------------------------------------------------------
  0. SETTINGS  (edit this line only)
---------------------------------------------------------------------------*/
%let path = C:\Users\ojoad\Desktop\Personal research\New folder\SAS project\pisa-us-replication-sas;      /* folder that holds the xlsx    */
%let infile = PISA2022_USA_ALL_VARIABLES.xlsx;

options nomprint validvarname=v7 dlcreatedir;
libname outdir "&path/output";            /* creates output/ if missing    */

/*---------------------------------------------------------------------------
  1. IMPORT AND KEEP THE VARIABLES WE NEED
---------------------------------------------------------------------------*/
proc import datafile="&path/&infile" dbms=xlsx out=work.raw replace;
  getnames=yes;
run;

/* PISA names put the number in the middle (PV1MATH), so SAS range lists such
   as PV1MATH-PV10MATH do not work. This macro writes the list out in full.  */
%macro pvlist(dom);
  %do _k = 1 %to 10; PV&_k.&dom %end;
%mend;

data work.pisa;
  set work.raw(keep=CNTSCHID CNTSTUID ST004D01T ESCS W_FSTUWT
                    W_FSTURWT1-W_FSTURWT80
                    %pvlist(MATH) %pvlist(READ) %pvlist(SCIE));
  /* gender: ST004D01T 1 = female, 2 = male */
  if ST004D01T = 2 then male = 1;
  else if ST004D01T = 1 then male = 0;
run;

/* Proficiency cut scores (OECD PISA 2022 technical report)                */
%let math_l2 = 420.07;  %let math_l5 = 606.99;
%let read_l2 = 407.47;  %let read_l5 = 625.61;
%let scie_l2 = 409.54;  %let scie_l5 = 633.33;

/* Indicator variables: one per plausible value                           */
data work.pisa;
  set work.pisa;
  array m{10} %pvlist(MATH);  array r{10} %pvlist(READ);
  array s{10} %pvlist(SCIE);
  array m2{10} L2_MATH_1-L2_MATH_10;  array m5{10} L5_MATH_1-L5_MATH_10;
  array mb{10} BL2_MATH_1-BL2_MATH_10;
  array r2{10} L2_READ_1-L2_READ_10;  array r5{10} L5_READ_1-L5_READ_10;
  array s2{10} L2_SCIE_1-L2_SCIE_10;  array s5{10} L5_SCIE_1-L5_SCIE_10;
  do i = 1 to 10;
    m2{i} = 100*(m{i} >= &math_l2);  m5{i} = 100*(m{i} >= &math_l5);
    mb{i} = 100*(m{i} <  &math_l2);
    r2{i} = 100*(r{i} >= &read_l2);  r5{i} = 100*(r{i} >= &read_l5);
    s2{i} = 100*(s{i} >= &scie_l2);  s5{i} = 100*(s{i} >= &scie_l5);
  end;
  drop i;
run;

/*---------------------------------------------------------------------------
  2. MACROS
  Note on subgroups: with replicate weights, estimating on a WHERE subset
  gives correct standard errors, because every replicate is computed on the
  same subset. That is why the macros take a WHERE= argument.
---------------------------------------------------------------------------*/
%macro ods_off; ods graphics off; ods exclude all; ods noresults; %mend;
%macro ods_on;  ods graphics on;  ods exclude none; ods results;   %mend;

/* Empty results table */
data work.results;
  length statistic $60;
  id = .; statistic = ""; estimate = .; se = .;
  stop;
run;

/* Rubin's rules over the 10 plausible values.
   Total variance = mean sampling variance + (1 + 1/10) * between-PV variance */
%macro rubin(id=, label=);
  proc sql noprint;
    create table work._one as
    select &id as id, "&label" as statistic length=60,
           mean(est) as estimate,
           sqrt(mean(se**2) + (1 + 1/10)*var(est)) as se
    from work._pv;
  quit;
  proc append base=work.results data=work._one force; run;
%mend;

/* Weighted mean of a variable for each PV.
   stem/suffix build the name: PV&i.MATH  or  L2_MATH_&i                    */
%macro pv_mean(id=, label=, stem=, suffix=, where=1);
  %ods_off
  %do i = 1 %to 10;
    proc surveymeans data=work.pisa varmethod=brr(fay=0.5) mean stderr;
      where &where;
      weight W_FSTUWT;
      repweights W_FSTURWT1-W_FSTURWT80;
      var &stem.&i.&suffix;
      ods output Statistics=work._s&i;
    run;
    data work._s&i; set work._s&i; pv=&i; est=Mean; se=StdErr;
      keep pv est se; run;
  %end;
  %ods_on
  data work._pv; set work._s1-work._s10; run;
  %rubin(id=&id, label=&label)
%mend;

/* Regression coefficient (a group difference) for each PV                  */
%macro pv_coef(id=, label=, dom=, x=, where=1, data=work.pisa);
  %ods_off
  %do i = 1 %to 10;
    proc surveyreg data=&data varmethod=brr(fay=0.5);
      where &where;
      weight W_FSTUWT;
      repweights W_FSTURWT1-W_FSTURWT80;
      model PV&i.&dom = &x;
      ods output ParameterEstimates=work._p&i;
    run;
    data work._p&i; set work._p&i; where upcase(Parameter)=upcase("&x");
      pv=&i; est=Estimate; se=StdErr; keep pv est se; run;
  %end;
  %ods_on
  data work._pv; set work._p1-work._p10; run;
  %rubin(id=&id, label=&label)
%mend;

/* R-square (percent) for each PV; SAS gives no SE for R-square            */
%macro pv_r2(id=, label=, dom=, x=, where=1, data=work.pisa);
  %ods_off
  %do i = 1 %to 10;
    proc surveyreg data=&data varmethod=brr(fay=0.5);
      where &where;
      weight W_FSTUWT;
      repweights W_FSTURWT1-W_FSTURWT80;
      model PV&i.&dom = &x;
      ods output FitStatistics=work._f&i;
    run;
    data work._f&i; set work._f&i; where Label1="R-Square";
      pv=&i; est=100*nValue1; se=.; keep pv est se; run;
  %end;
  %ods_on
  data work._pv; set work._f1-work._f10; run;
  %rubin(id=&id, label=&label)
%mend;

/*---------------------------------------------------------------------------
  3. ESTIMATES
---------------------------------------------------------------------------*/
/* 3a. Mean performance */
%pv_mean(id=1,  label=Mean MATH, stem=PV, suffix=MATH)
%pv_mean(id=2,  label=Mean READ, stem=PV, suffix=READ)
%pv_mean(id=3,  label=Mean SCIE, stem=PV, suffix=SCIE)

/* 3b. Proficiency levels */
%pv_mean(id=4,  label=% at Level 2+ MATH, stem=L2_MATH_, suffix=)
%pv_mean(id=5,  label=% at Level 5+ MATH, stem=L5_MATH_, suffix=)
%pv_mean(id=6,  label=% at Level 2+ READ, stem=L2_READ_, suffix=)
%pv_mean(id=7,  label=% at Level 5+ READ, stem=L5_READ_, suffix=)
%pv_mean(id=8,  label=% at Level 2+ SCIE, stem=L2_SCIE_, suffix=)
%pv_mean(id=9,  label=% at Level 5+ SCIE, stem=L5_SCIE_, suffix=)

/* 3c. Gender: difference = boys minus girls */
%pv_coef(id=10, label=Gender gap MATH (boys-girls), dom=MATH, x=male, where=male ne .)
%pv_coef(id=11, label=Gender gap READ (boys-girls), dom=READ, x=male, where=male ne .)
%pv_mean(id=12, label=% below Level 2 MATH boys,  stem=BL2_MATH_, suffix=, where=male=1)
%pv_mean(id=13, label=% Level 5+ MATH boys,       stem=L5_MATH_,  suffix=, where=male=1)
%pv_mean(id=14, label=% below Level 2 MATH girls, stem=BL2_MATH_, suffix=, where=male=0)
%pv_mean(id=15, label=% Level 5+ MATH girls,      stem=L5_MATH_,  suffix=, where=male=0)

/* 3d. Socio-economic status (ESCS) */
/* Weighted quartiles of ESCS among students with a valid ESCS */
proc univariate data=work.pisa noprint;
  where ESCS ne .;
  weight W_FSTUWT;
  var ESCS;
  output out=work._q pctlpts=25 75 pctlpre=Q;
run;
data _null_; set work._q; call symputx("q1", Q25); call symputx("q3", Q75); run;

data work.pisa_escs;
  set work.pisa;
  where ESCS ne .;
  if ESCS <= &q1 then quarter = 1;
  else if ESCS >= &q3 then quarter = 4;
  top_q = (quarter = 4);
run;

%pv_coef(id=16, label=ESCS top-bottom quarter gap MATH, dom=MATH, x=top_q,
         where=quarter in (1,4), data=work.pisa_escs)
%pv_r2(id=17, label=% variance in MATH explained by ESCS, dom=MATH, x=ESCS,
       data=work.pisa_escs)

/* 3e. Academic resilience: disadvantaged students (bottom ESCS quarter)
       who score in the top quarter of math in their own country.
       The top quarter is set on ALL US students (work.pisa), not only those
       with a valid ESCS. This matches OECD's published 11%.                */
%macro resilience;
  %do i = 1 %to 10;
    proc univariate data=work.pisa noprint;
      weight W_FSTUWT; var PV&i.MATH;
      output out=work._t&i pctlpts=75 pctlpre=T;
    run;
    data _null_; set work._t&i; call symputx("t&i", T75); run;
  %end;
  data work.pisa_escs; set work.pisa_escs;
    array p{10} %pvlist(MATH); array t{10} RES_1-RES_10;
    %do i = 1 %to 10; t{&i} = 100*(p{&i} >= &&t&i); %end;
  run;
%mend;
%resilience

/* pv_mean reads work.pisa, so point it at the ESCS file for this one */
%macro pv_mean_escs(id=, label=, stem=, where=1);
  %ods_off
  %do i = 1 %to 10;
    proc surveymeans data=work.pisa_escs varmethod=brr(fay=0.5) mean stderr;
      where &where; weight W_FSTUWT; repweights W_FSTURWT1-W_FSTURWT80;
      var &stem.&i;
      ods output Statistics=work._s&i;
    run;
    data work._s&i; set work._s&i; pv=&i; est=Mean; se=StdErr;
      keep pv est se; run;
  %end;
  %ods_on
  data work._pv; set work._s1-work._s10; run;
  %rubin(id=&id, label=&label)
%mend;
%pv_mean_escs(id=18, label=% disadvantaged who are resilient (MATH),
              stem=RES_, where=quarter=1)

/*---------------------------------------------------------------------------
  4. COMPARE WITH OECD PUBLISHED VALUES
  Source: OECD PISA 2022 Results, Country Note: United States (means from
  PISA 2022 Results Volume I). OECD reports whole numbers, so a match means
  our estimate rounds to the published figure. Level 2+ math is published
  as 66%, so below Level 2 is 34%.
---------------------------------------------------------------------------*/
data work.oecd;
  input id oecd_published;
  datalines;
1 465
2 504
3 499
4 66
5 7
6 80
7 14
8 78
9 11
10 13
11 -22
12 33
13 10
14 35
15 5
16 102
17 15
18 11
;
run;

proc sort data=work.results; by id; run;
data outdir.us_replication;
  merge work.results(in=a) work.oecd;
  by id;
  if a;
  estimate = round(estimate, 0.01);
  se       = round(se, 0.01);
  match    = ifc(round(estimate, 1) = oecd_published, "Yes", "No");
  label statistic="Statistic" estimate="Our estimate" se="Standard error"
        oecd_published="OECD published" match="Matches (rounded)";
run;

/*---------------------------------------------------------------------------
  5. OUTPUT
---------------------------------------------------------------------------*/
ods excel file="&path/output/US_replication_results.xlsx"
          options(sheet_name="Replication" embedded_titles="yes");
title "PISA 2022 United States: SAS replication of OECD published results";
footnote "10 plausible values (Rubin's rules) and Fay BRR, 80 replicate weights, k = 0.5. R-square has no SE in PROC SURVEYREG.";
proc print data=outdir.us_replication label noobs;
  var statistic estimate se oecd_published match;
run;
ods excel close;

title "PISA 2022 United States: SAS replication of OECD published results";
proc print data=outdir.us_replication label noobs;
  var statistic estimate se oecd_published match;
run;
title; footnote;
