# unit rs-measures: Epidemiological measures and biostatistics

## Measuring disease

### note rs-incidence-prevalence: Incidence vs prevalence
links: rs-cross-sectional, rs-cohort

A town has 10,000 people. On 1 January, 200 of them have diabetes. During the year, 98 new cases appear among the 9,800 people who did not have diabetes. These numbers give two different measures: prevalence and incidence. {Notes p.10}

#### Prevalence and incidence

Prevalence counts all existing cases, old and new, at a given time, divided by the total population. It comes from cross-sectional studies. {Notes p.10}

Incidence counts the new cases during a period, divided by the population at risk (the people free of the disease at the start). It comes from cohort studies. {Notes p.10}

For incidence, the denominator leaves out people who already have the disease. {Notes p.10}

Prevalence ≈ incidence × duration of the disease. So when people live longer with a disease that is not cured (for example HIV on ART), prevalence rises even if incidence stays the same. {Notes p.10}

#### Worked example

- Prevalence on 1 January = 200 ÷ 10,000 = 0.02 = 2%.
- Incidence during the year = 98 ÷ 9,800 = 0.01 = 10 per 1000 at risk.
{Notes p.10}

! Prevalence = all cases ÷ whole population. Incidence = new cases ÷ population at risk. {Notes p.10}

### note rs-rates: Vital and outbreak rates with calculations
links: rs-incidence-prevalence

A district has a mid-year population of 200,000. In one year there were 4,000 live births, 120 infant deaths and 12 maternal deaths. Vital rates turn such counts into numbers that can be compared between places and years. {Notes p.10}

#### The formulas

- Crude birth rate (CBR) = live births ÷ mid-year population × 1000.
- Infant mortality rate (IMR) = deaths under 1 year ÷ live births × 1000.
- Neonatal mortality rate = deaths in the first 28 days ÷ live births × 1000.
- Maternal mortality ratio (MMR) = maternal deaths ÷ live births × 100,000.
- Case fatality rate (CFR) = deaths from a disease ÷ cases of that disease × 100.
- Attack rate = people who became ill ÷ people exposed × 100. It is used in outbreaks.
{Notes p.10}

The IMR and MMR use live births as the denominator, not the total population. {Notes p.10}

The CFR measures how deadly a disease is, not how common it is. {Notes p.10}

#### Worked examples

- CBR = 4,000 ÷ 200,000 × 1000 = 20 per 1000 population.
- IMR = 120 ÷ 4,000 × 1000 = 30 per 1000 live births.
- MMR = 12 ÷ 4,000 × 100,000 = 300 per 100,000 live births.
- CFR: 50 cholera cases and 5 deaths give 5 ÷ 50 × 100 = 10%.
- Attack rate: 200 people ate at a wedding and 60 got sick, giving 60 ÷ 200 × 100 = 30%.
{Notes p.10}

! IMR and MMR are divided by live births; MMR is per 100,000. {Notes p.10}

## Screening

### note rs-screening: Screening tests: sensitivity, specificity, PPV, NPV and screening bias

A new rapid test is used on 1000 people. 100 of them truly have the disease. The test is positive in 90 of these, and also in 40 people who do not have the disease. Four measures describe how good the test is. {Notes p.11}

#### The four measures

- Sensitivity = TP ÷ (TP + FN): how well the test detects people who are truly sick. A highly sensitive test gives few false negatives.
- Specificity = TN ÷ (TN + FP): how well the test clears people who are truly healthy. A highly specific test gives few false positives.
- Positive predictive value (PPV) = TP ÷ all positive tests.
- Negative predictive value (NPV) = TN ÷ all negative tests.
{Notes p.11}

(TP = true positives, FN = false negatives, FP = false positives, TN = true negatives.) {Notes p.11}

The PPV rises when the disease becomes more common (higher prevalence). Sensitivity and specificity do not change with prevalence. {Notes p.11}

#### Worked example

- TP = 90, FN = 100 − 90 = 10, FP = 40, TN = 900 − 40 = 860.
- Sensitivity = 90 ÷ 100 = 90%. Specificity = 860 ÷ 900 = 95.6%.
- PPV = 90 ÷ (90 + 40) = 90 ÷ 130 = 69.2%. NPV = 860 ÷ (860 + 10) = 860 ÷ 870 = 98.9%.
{Notes p.11}

#### Screening bias and levels of prevention

Lead-time bias: screening finds the disease earlier, so survival counted from diagnosis looks longer, but the person dies at the same time. {Notes p.11}

Length-time bias: screening picks up more slow-growing, milder cases, so screened cases seem to do better. {Notes p.11}

Screening is secondary prevention (early detection). Primary prevention stops the disease from happening; tertiary prevention limits disability. {Notes p.11}

! Sensitivity and specificity do not change with prevalence; PPV rises as prevalence rises. {Notes p.11}

## Biostatistics

### note rs-descriptive-scales: Scales of measurement and descriptive statistics
links: rs-pvalue-ci

Five patients stay in hospital for 2, 3, 3, 4 and 28 days. Describing data like these needs two things: knowing the type of variable, and choosing the right summary. {Notes p.11}

#### Scales of measurement

- Nominal: categories with no order, such as sex, blood group, religion or marital status.
- Ordinal: ordered categories with unequal gaps, such as pain (mild, moderate, severe), education level or cancer stage.
- Interval: equal gaps but no true zero, such as temperature in °C.
- Ratio: equal gaps with a true zero, such as weight, height, age, income or haemoglobin.
{Notes p.11}

#### Descriptive statistics

- Mean = the sum ÷ the number of values.
- Median = the middle value when the values are put in order.
- Mode = the most frequent value.
- Range = the highest value − the lowest.
- Standard deviation (SD) = the spread of the values around the mean.
{Notes p.12}

For normal (symmetric) data, report the mean and SD. For skewed data or data with outliers, report the median and interquartile range. For nominal data, report the mode and percentages. {Notes p.12}

#### Worked example

- Mean = (2 + 3 + 3 + 4 + 28) ÷ 5 = 40 ÷ 5 = 8 days.
- Median = 3 (the middle value). Mode = 3. Range = 28 − 2 = 26.
{Notes p.12}

The outlier (28) pulls the mean up, so the median (3) describes a typical stay better. {Notes p.12}

! Skewed data or outliers: use the median, not the mean. {Notes p.12}

### note rs-pvalue-ci: P-value and confidence interval
links: rs-hypothesis-variables, rs-or-rr

A study reports: "ANC visits and facility delivery: AOR = 2.5, 95% CI 1.4–4.3, p = 0.002." Reading this sentence needs the p-value and the confidence interval. {Notes p.12}

#### The p-value

The p-value is the probability of getting a result this extreme if the null hypothesis were true. {Notes p.12}

At α = 0.05, a p-value below 0.05 is statistically significant, and H0 is rejected. A p-value of 0.05 or more is not significant, and H0 is not rejected. {Notes p.12}

#### The confidence interval

A 95% confidence interval (CI) is a range that likely contains the true value in the population. {Notes p.12}

- For an OR or RR, a CI that includes 1 is not significant. A CI entirely above 1 shows a risk factor; entirely below 1, a protective factor.
- For a difference in means, a CI that includes 0 is not significant.
- A narrow CI is more precise, usually because the sample is larger.
{Notes p.12}

#### Reading the example

The AOR of 2.5 means women with ANC visits had 2.5 times the odds of facility delivery. The CI of 1.4–4.3 does not include 1, and p = 0.002 is below 0.05, so the result is significant. {Notes p.12}

Statistical significance does not prove cause, and it does not mean the effect is large. {Notes p.12}

! For an OR or RR, a 95% CI that includes 1 means the result is not significant. {Notes p.12}