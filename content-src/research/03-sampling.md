# unit rs-sampling: Sampling, sample size, data quality and bias

## Sampling

### note rs-probability-sampling: Probability sampling methods
links: rs-nonprobability-sampling, rs-sample-size

A researcher has a list of 1200 households and needs 200 of them. She picks a random number from 1 to 6, then takes every 6th household. This is one of the probability sampling methods. {Notes p.7}

#### What probability sampling means

In probability sampling every unit has a known chance of being selected, and that chance is not zero. Because of this, the results can be generalised to the whole population. {Notes p.7}

#### The methods

- Simple random: selection by lottery, a random number table or a computer. It needs a full list of the population (the sampling frame).
- Systematic: every k-th unit after a random start, where k = N ÷ n.
- Stratified: divide the population into similar groups (strata, for example urban and rural, or by sex), then sample randomly from each stratum.
- Cluster: randomly select whole groups (villages, schools, kebeles) and study everyone in them.
- Multistage: sampling in stages, for example districts, then kebeles, then households.
{Notes p.7}

#### Worked example: systematic sampling

k = N ÷ n = 1200 ÷ 200 = 6. With a random start between 1 and 6, say 4, the sample is households 4, 10, 16, 22 and so on. {Notes p.7}

The difference between stratified and cluster sampling is a common exam point: in stratified sampling you sample from every group; in cluster sampling you sample some groups and take all their members. {Notes p.7}

! Stratified = some people from every group. Cluster = all people from some groups. {Notes p.7}

### note rs-nonprobability-sampling: Non-probability sampling methods
links: rs-probability-sampling, rs-cross-sectional

A researcher studying people who inject drugs finds a few participants, then asks each of them to refer others they know. This is snowball sampling, a non-probability method. {Notes p.7}

In non-probability sampling the selection is not random, so the results cannot safely be generalised to the whole population. {Notes p.7}

#### The methods

- Convenience: whoever is easily available, for example the patients present today.
- Purposive (judgemental): the researcher chooses people who have specific knowledge or experience. It is common in qualitative studies.
- Snowball: participants recruit others. It is used for hidden or hard-to-reach groups, such as drug users or sex workers.
- Quota: fixed numbers are filled for each category (for example 50 men and 50 women), without random selection.
{Notes p.7}

Quota sampling looks like stratified sampling, but the selection inside each group is not random. {Notes p.7}

! Snowball sampling reaches hidden groups; purposive sampling is typical of qualitative research. {Notes p.7}

## Sample size

### note rs-sample-size: Sample size for a single population proportion
links: rs-probability-sampling

A researcher wants to estimate the prevalence of anaemia. A previous study found 40%. She wants 95% confidence and a 4% margin of error. The single population proportion formula tells her how many people to include. {Notes p.8}

#### The formula

n = Z² × p × (1 − p) ÷ d² {Notes p.8}

- Z = 1.96 for 95% confidence.
- p = the expected proportion, taken from a previous study.
- d = the margin of error.
{Notes p.8}

If there is no previous study, use p = 50% (0.5). This gives the largest sample. {Notes p.8}

Then add extra people for non-response, often 10%. {Notes p.8}

If the total population (N) is under 10,000, apply the correction: nf = n ÷ (1 + n/N). {Notes p.8}

Always write proportions as decimals: 40% = 0.4 and 4% = 0.04. {Notes p.8}

#### Worked example: anaemia

- n = 1.96² × 0.4 × 0.6 ÷ 0.04²
- = 3.8416 × 0.24 ÷ 0.0016 = 0.922 ÷ 0.0016 ≈ 576
- Adding 10% for non-response: 576 × 1.1 = 633.6, so 634 people.
{Notes p.8}

#### Worked example: no previous study

- n = 1.96² × 0.5 × 0.5 ÷ 0.05² = 3.8416 × 0.25 ÷ 0.0025 ≈ 384
- If the population is only 1000: nf = 384 ÷ (1 + 384/1000) = 384 ÷ 1.384 = 277.5, so 278 people.
{Notes p.8}

! n = Z² × p × (1 − p) ÷ d², with Z = 1.96 and p = 0.5 when no previous study exists. {Notes p.8}

## Data quality

### note rs-tools-validity: Data collection tools, validity, reliability and pretest
links: rs-bias

Before the main survey, a researcher tries her questionnaire on a small group of similar people in a nearby district. This pretest finds problems in the tool before it is used for real. {Notes p.8}

#### Tools and data

Tools include structured questionnaires (filled in by an interviewer or by the participant), checklists, observation, interview guides (for qualitative studies) and record reviews. {Notes p.8}

Primary data are collected by the researcher. Secondary data come from existing records, registers or reports such as the DHS. {Notes p.8}

Translate the tool into the local language, then translate it back into English to check that the meaning has not changed. {Notes p.8}

#### Validity and reliability

Validity means the tool measures what it is meant to measure (accuracy). {Notes p.8}

Reliability means the tool gives the same result when it is used again (consistency, precision). {Notes p.8}

A tool can be reliable without being valid, but a valid tool must also be reliable. For example, a weighing scale that always reads 2 kg too high is reliable (consistent) but not valid. {Notes p.9}

#### Pretest and supervision

Pretest the tool on a small group, commonly about 5% of the sample, outside the study area. This finds unclear questions and timing problems, and the tool is then revised. {Notes p.9}

Train the data collectors, and have supervisors check the questionnaires for completeness every day. {Notes p.9}

! Validity = accuracy; reliability = consistency. Pretest outside the study area on about 5% of the sample. {Notes p.8}

## Bias

### note rs-bias: Bias and confounding
links: rs-case-control, rs-hypothesis-variables

In a case-control study, mothers of babies with birth defects remember the medicines they took in pregnancy much better than mothers of healthy babies. This difference in memory distorts the results: it is recall bias. {Notes p.9}

Bias is a systematic error that gives a wrong estimate. {Notes p.9}

#### Types of bias

- Selection bias: the people studied differ from the target population, for example when only hospital patients are studied or many people do not respond.
- Information (measurement) bias: the exposure or outcome is measured or classified wrongly.
- Recall bias: cases remember past exposures differently from controls. It is typical of case-control studies.
- Interviewer bias: the interviewer asks or records differently depending on the participant's group.
- Hawthorne effect: people change their behaviour because they know they are being observed.
{Notes p.9}

Confounding is different from bias: a third factor linked with both the exposure and the outcome mixes up their effect. {Notes p.9}

#### Reducing bias and confounding

Bias is reduced by random sampling, blinding, standard tools, trained interviewers and a high response rate. {Notes p.9}

Confounding is controlled by randomisation, restriction, matching, and stratified or multivariable analysis. {Notes p.9}

! Recall bias belongs to case-control studies; the Hawthorne effect means people change because they are watched. {Notes p.9}