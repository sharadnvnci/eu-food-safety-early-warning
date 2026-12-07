# Literature Review: Early-Warning Risk Ranking of EU Food-Safety Alerts for Plant-Based Imports

## 1. Problem statement and scope

**Project.** EU food-safety early warning using trade patterns and risk indicators.

**Research question.** Do trade-flow anomalies and historical risk indicators improve the dynamic risk ranking of EU food-safety alerts for plant-based imports, compared with historical alert data alone? The answer is yes or no, decided by the backtest results.

**What the system produces.** A risk score and a risk tier (low, medium, high) for each origin country × commodity group, at HS-2 level (with HS-4 kept in staging tables), × quarter, so border controls can check the highest-ranked import routes first. Example: plant-based capsicum from South Africa receives an early-warning score for each quarter of 2025–2026, based on trade patterns and risk indicators up to 2024. It is a warning to check, not a certainty, and not an exact count of future alerts; exact time-series forecasting is left to future work.

**Why all four sources.** A ranking built from RASFF history alone already exists in practice (past offenders are checked more). The project only adds value if trade flows (Eurostat) and risk indicators (EFSA residue monitoring, FAOSTAT pesticide use) improve on that history-only ranking.

**Unit and timing.** Origin country × commodity group (HS-2, with HS-4 kept in staging tables) × year-quarter. Quarterly scoring fits the regulatory cycle: Regulation (EU) 2019/1793 requires the Commission to review its lists of high-risk imports at least every six months [25], so a quarterly score gives a mid-cycle warning. It also smooths week-to-week RASFF noise and matches quarterly trade seasonality.

**Plant-based scope.** All RASFF notifications are loaded; the model uses the plant-based food subset, restricted to imports from non-EU origins.

| Dataset | Role | Content in the repository | Period | Grain used in the model |
|---|---|---|---|---|
| RASFF (pre-2021 XLSX [33] + RASFF Window JSON [29]) | Target and alert history | 91,024 notifications in MongoDB `raw_rasff` (57,278 Excel-only, 29,710 JSON-only, 4,036 both); 40,286 in five plant categories | 1979–Dec 2026 | Origin × HS-2 × quarter, mapped from text |
| Eurostat Comext DS-045409 [28] | Trade flows and anomalies: quantity, value, unit price, quarter-on-quarter and year-on-year change | 5,648 rows: EU27 imports of HS-4 0702, 0805, 0806, 0904, 1006 from 10 origins | Jan 2020–Dec 2025, monthly | Rolled up to HS-2 (07, 08, 09, 10) × quarter |
| EFSA pesticide residue report, Annex II [24] | Risk indicators: exceedances, near-misses, border-check frequency | Tables 2.2 (4,083 rows), 2.4 (77), 2.5 (2,156) | Report year 2024 | Origin × HS-2 × year, lagged one year |
| FAOSTAT Pesticides Use [27] | Upstream risk indicator: pesticide intensity | 104,650 rows, 248 areas | 1990–2024, annual | Origin × year, lagged one to two years |

Country names are harmonised to ISO-3 through `dim_country` (250 countries) and `dim_country_alias` (452 raw strings), built with the `country_converter` package [32].

**Open team decisions.** (1) Whether nuts and oilseeds stay in scope: their RASFF alerts are driven mainly by mycotoxins and pathogens, while EFSA and FAOSTAT measure pesticides. (2) Whether pesticide-residue alerts are the primary target, with all-hazard plant alerts as a secondary benchmark. (3) Exact training and backtest years, pending checks of each dataset's date range.

## 2. The problem: RASFF warns late, and its counts mix risk with scrutiny

RASFF records a hazard only after an official control finds it, and how many alerts a route gets depends partly on how hard it is inspected. An early-warning ranking therefore needs signals from outside RASFF, and it must avoid simply re-ranking the routes that inspectors already watch.

**Reactive by design.** Marvin et al. reviewed early-warning systems and classed RASFF as hazard-focused: hazards are recorded once detected, so action is reactive. They called for predictive systems built on a holistic principle, where developments outside the food chain help anticipate hazards [1].

**RASFF alone is not enough.** Kleter et al. tracked RASFF notifications from July 2003 to June 2007 in product and hazard categories and three-month bins, and recommended adding complementary data, such as surveillance patterns and background data on hazards [2]. EFSA's emerging-risk procedure likewise monitors data on drivers of risk, not only past incidents [3]. The EU HOLiFOOD project (2022–2026) is building an AI and big-data early-warning system on the same holistic principle, for maize, lentils and chicken [35].

**Counts reflect scrutiny as well as risk.** Kowalska and Manning warned against using RASFF as a predictive or trend tool without care, because changes in food law alter how often border and market sampling happens [4]. Pigłowski lists further limits: restricted historical access, data errors, the exclusion of the United Kingdom, and no information on operators [5]. Raszka et al. test this directly: using 56 versions of the EU increased-controls lists (2010–2026) and monthly RASFF counts per country × commodity × hazard, they run a stacked Poisson event study of listing and delisting decisions to ask whether notifications measure risk or scrutiny [34]. Their article is submitted to *Food Control*; the data and code are public.

**What this means for us.** A ranking that only learns "past alerts lead to future alerts" may only be learning where inspectors already look. That is why the history-only ranking is the baseline, why border-check frequency is a feature, and why trade anomalies and residue indicators must earn their place by improving on that baseline.

## 3. Risk prediction and prioritisation studies on RASFF

Most RASFF models classify a property of a notification that already exists (fraud type, hazard, seriousness). Few score future risk, and none found here ranks import routes (origin × product) for the coming period using trade and residue indicators. The table summarises what each study predicted, with what data, and how it was tested.

| Study | Data | What is predicted | Method | Test design | Reported result |
|---|---|---|---|---|---|
| Bouzembrak & Marvin, 2016 [6] | 749 RASFF fraud notifications, 2000–2013 | Fraud type for a known product and origin | Bayesian network | Trained 2000–2013, tested on 88 notifications from 2014 | 80% correct for product–country pairs seen before; 52% for new ones |
| Marvin et al., 2016 [7] | 1,393 fraud cases from RASFF and EMA, 15 data sources | Fraud type | Bayesian network | Not stated in abstract | 91.5% accuracy |
| Bouzembrak & Marvin, 2019 [8] | 3,781 fruit and vegetable notifications from India, Turkey, Netherlands, 2005–2015, plus climate, pesticide and fertiliser use, price, production | Hazard category | Bayesian network | Random split | 95% accuracy; product category, notifying country, yearly production, MRL ratio and origin among top factors |
| Nogales et al., 2022 [9] | Scraped RASFF notifications | Three stages of a simplified RASFF workflow | MLP and 1D-CNN with entity embeddings vs. random forest | Held-out test set | 86.81%, 82.31%, 88.94% accuracy |
| Sari et al., 2025 [10] | RASFF records | Risk classification (serious or not) | LR, SVM, RF vs. BERT, RoBERTa, BioBERT, with SHAP | Not a forecast | SHAP ranks salmonella, aflatoxins, listeria and sulphites as key factors |
| Liu et al., 2022 [11] | Dairy indicators (e.g. raw milk price), six EU countries, 2008–2019 | Anomalies that precede RASFF notifications | Unsupervised anomaly detection, Bayesian network | Cross-correlation with notifications | Milk-price anomalies preceded notifications; lags of over 12 months observed |
| Buğdalı et al., 2026 [12] | Monthly RASFF dairy notifications, 2001–2024, plus 15 economic, environmental, social and technological indicators for five EU countries | Probability of a notification in a month | Recurrent network with learned imputation | Contiguous time blocks; shuffled 80/20 | Forecasts with interpretation of driver lags |
| Radhakrishnan & Vijayarajan, 2026 [13] | RASFF fields only | Serious vs. non-serious notification | Eight classifiers incl. XGBoost, LightGBM, stacking | Temporal 80/20 | Accuracy 0.843 vs. 0.823 for always predicting the majority class |
| Wang et al., 2026 [14] | 11 million Chinese test records, city × month, plus yearbook data incl. agricultural import and export volumes | High or low risk next month per city | XGBoost, LSTM, GRU, Transformer | Pre-2022 train, 2022 onward test | Proposed Transformer F1 0.624 (AUC 0.912) vs. XGBoost F1 0.369 |

**Lessons for our design.** First, history dominates: the 2016 model fell from 80% to 52% on product–country pairs it had not seen [6], so the history-only ranking is the baseline every enriched model must beat. Second, gains over trivial baselines can be small: [13] beat the majority class by two points, so results are reported as lift over the baseline, not raw accuracy. Third, external drivers have been added before [8], [12], [14], but none of these studies measured what each source added; [14] credits its gain to richer inputs and pretraining together. Fourth, Sari et al. used SHAP to explain which factors drive a risk class [10]; the same kind of explanation lets our ranking show why a route is flagged.

## 4. Literature on each of our datasets

Each of our four sources has been studied, but mostly alone or in pairs, at annual or national level, and to describe or explain alerts rather than to rank future risk. This section follows the datasets in the order of the pipeline.

### 4.1 RASFF: what plant-product notifications show

- Plant-origin products account for more than 43% of RASFF notifications in 1979–2020; nuts, nut products and seeds and fruits and vegetables dominate. The analysis used the pre-2021 public XLSX, the same file the team loaded [15].
- Pesticide residues gave 8,013 notifications in 1981–2020 and are the third most reported hazard category [16].
- Border rejections in 2008–2023 were analysed by hazard, product, notifying country and origin; the United Kingdom has been excluded from RASFF since 2021 [17].
- These studies are descriptive (cluster analysis, pivot tables). None normalises by trade or forecasts.
- **Data note:** the RASFF Window public search covers mainly notifications from 2020 onward [29] (the team's pull returned 33,774, of which 315 were dated before 2020), which is why the team combined the pre-2021 XLSX with RASFF Window JSON and kept 4,036 overlapping references as Excel+JSON documents.

**Hazard mix matters for scope.** Across all RASFF notifications, the team's audit found pathogenic micro-organisms (18,127), mycotoxins (16,048) and pesticide residues (11,255) as the largest hazard categories. Plant notifications concentrate in nuts and seeds and in fruits and vegetables [15]; pesticide residues are mostly reported for fruits, vegetables, herbs and spices from third countries [16]. Because EFSA and FAOSTAT measure pesticides, a pesticide-residue target links most directly to the risk indicators, which is why the team is weighing a pesticide-only primary target and the place of nuts.

**Data rules that follow from these limits (team audit):** keep food only (not feed or food-contact materials); for references in both Excel and JSON, use the JSON record once; take origin only from the ORIGIN flag, not from distributors or the subject text; drop withdrawn notifications; keep non-EU origins only; check volumes around the 2020–2021 format change for artificial jumps.

### 4.2 Eurostat trade: exposure and the link to alerts

- Zhang et al. divided each origin's cumulative RASFF alerts (2006–2010) by its food import value from Eurostat; only seven of the 15 most-notified origins stayed in the top 15 once trade was accounted for. The study was descriptive, with no model [18].
- EFSA assessed Comext and Comtrade for emerging-risk identification through five commodity case studies and found Comext useful when combined with other sources [19].
- Trade economists have joined RASFF to trade flows. Jaud et al. built a product sanitary-risk index from counts of EU border alerts and showed that for riskier products the EU added import sources but concentrated volumes among fewer of them [20]. Beestermöller et al. combined RASFF with Chinese firm-level exports (2000–2011) and found border rejections raise exporter turnover [22]. Baylis et al. analysed the trade effects of EU import refusals [23].
- Jouanjean et al. showed with US refusals that the odds of a refusal rise by 62% if a related product from the same country was refused in the previous year, and by over 100% after a refusal of the same product from a neighbour [21]. This is the reputation effect that makes alert history a strong but self-reinforcing predictor.
- **Gap for us:** trade has been linked to alerts to describe them [18], to study trade effects with annual data [20]–[23], or, alongside border-control lists, to test whether alerts reflect scrutiny [34]. None uses trade-flow anomalies (quarter-on-quarter and year-on-year change, unit-price shifts, volume-normalised alert rates) to rank which origin × product routes to check next.

### 4.3 EFSA residue monitoring and border checks

- The 2024 EU report on pesticide residues, the source of the team's Annex II tables, analysed 39,433 imported samples under increased import controls: about 5.5% exceeded EU limits and 3.6% were non-compliant [24]. It is the first report to separate increased-import-control samples from national programmes [24].
- Regulation (EU) 2019/1793 sets which foods from which countries face increased identity and physical checks, and at what frequency; it is amended regularly using RASFF notifications and official-control results [25]. EFSA Table 2.4 records this schedule, so it measures inspection intensity directly.
- Wolniak and Grebski compared the 27 member states for 2020 and 2022 and found RASFF notifications correlated with pesticide MRL exceedance (r ≈ 0.72 in 2022, weakly negative in 2020). The unit is the notifying member state, the design is cross-sectional, and no trade data or forecast is used [26].
- **Gap for us:** border-check frequencies have been used to explain RASFF counts [34], and MRL exceedances have been compared with RASFF per member state [26]. No study uses EFSA exceedances, near-miss results and check frequencies by origin and commodity as features in a forward risk ranking.

**Features the team will build from EFSA.** Near-miss samples (result above the MRL but judged compliant because of measurement uncertainty) capture rising residue pressure before it becomes non-compliance. Objective (random) sampling is kept apart from suspect and border sampling, because targeted sampling over-represents known problems. The table's RASFF-notification column is dropped from predictors to avoid leakage, and all EFSA features are lagged at least one year. More EFSA years could come from CHEFS, a Wageningen database that consolidates EFSA monitoring data on pesticide residues, veterinary drug residues and contaminants for 2000–2024 [36].

### 4.4 FAOSTAT pesticide use as an upstream driver

- FAOSTAT's Pesticides Use domain reports agricultural pesticide use by country and pesticide group from 1990, with intensity indicators per area of cropland [27].
- Bouzembrak and Marvin used pesticide and fertiliser use with climate and economic data for three origins and found production and MRL ratio among the strongest factors for fruit and vegetable hazards [8].
- **Gap for us:** pesticide use has been tried for three origins with annual data and a random split [8]. It has not been tested as a lagged, origin-level indicator in a risk ranking across several exporters. The team will use use per area of cropland (kg/ha) so large farming nations are not penalised for size, flag imputed values, and lag the feature one to two years.

### 4.5 Linking the sources

Country names differ across all four sources (RASFF free text, Eurostat ISO-2 codes, FAOSTAT M49 codes, EFSA names with codes). The team harmonised them with the `country_converter` package, which matches names to ISO and UN classifications with regular expressions [32].

## 5. Gap analysis

No study found in this review ranks future food-safety risk for EU import routes (origin × product × quarter) by combining RASFF history with trade-flow anomalies, residue-monitoring and pesticide-use indicators, and tests whether these improve on a history-only ranking. The table compares the closest studies on the same criteria.

| Study | Question asked | Unit | Trade data | EFSA residues or border checks | Pesticide use | Ranks future risk | Out-of-time test |
|---|---|---|---|---|---|---|---|
| Nogales et al., 2022 [9] | Product, hazard, decision of a notification | Notification | No | No | No | No | No |
| Liu et al., 2022 [11] | Anomalies preceding dairy notification | Country × month (dairy) | No | No | No | Signals only | No supervised test |
| Sari et al., 2025 [10] | Risk class of a notification | Notification | No | No | No | No | No |
| Wolniak & Grebski, 2025 [26] | RASFF counts vs MRL exceedance | Member state × year | No | MRL exceedance % | No | No | Cross-sectional |
| Buğdalı et al., 2026 [12] | Dairy notification in a month | EU producer country × month | Not verified among its 15 indicators | No | No | Yes | Shuffled time blocks |
| Radhakrishnan & Vijayarajan, 2026 [13] | Serious vs non-serious | Notification | No | No | No | No | Yes |
| Raszka et al., 2026 [34] | Do alerts measure risk or scrutiny? (causal) | Country × commodity × hazard × month | Eurostat Comext retrieved | Border-control lists and check frequencies | No | No | Event study |
| Wang et al., 2026 [14] | High or low risk next month (China, not RASFF) | City × month | Agricultural import and export volumes | No | No | Yes | Yes |
| This project | Which routes to check next quarter | Origin × HS-2 × quarter | Volume, unit price, QoQ and YoY anomalies | Exceedances, near-misses, check frequency | Lagged kg/ha | Yes | Yes |

### Gaps this project addresses

1. **Ranking, not labelling.** Most models label notifications that already exist [6], [8]–[10], [13]. The two that score future risk cover dairy in EU producer countries [12] or Chinese cities [14]. We rank plant-based import routes for the next quarter.
2. **Trade as an early signal, not only as context.** Trade has been joined to RASFF to describe or explain alerts [18], [20]–[23], [34]. We use trade-flow anomalies and volume-normalised alert rates as ranking features, so a route that is risky can be told apart from one that is merely large.
3. **Residue and pesticide indicators by route.** EFSA results have been compared with RASFF only per member state and year [26], and border-check lists have been used for causal inference [34]. We use exceedances, near-misses, check frequencies and exporter pesticide intensity as lagged features by origin and commodity.
4. **Measured added value.** Earlier work adds external data without isolating its effect [8], [12], [14]. We compare a history-only ranking with rankings enriched by each source in turn, on unseen quarters, and answer the research question yes or no from those results.

**Limits to state honestly.** EFSA data cover the 2024 report only, so EFSA features can score 2025 onward unless earlier reports are loaded. The trade pull covers 10 origins and five HS-4 headings, so HS-2 groups built from it hold only those headings. RASFF has no HS code, so text-to-product mapping errors affect the target. The gap claim rests on 36 checked sources, not a full database search.

## 6. What the literature means for our method

| Finding in the literature | Source | Design choice |
|---|---|---|
| Alert history predicts future alerts partly because inspections target past offenders | [6], [21], [34] | History-only ranking as the baseline; border-check frequency as a feature |
| RASFF counts depend on sampling and inspection effort | [4], [34] | Volume-normalised alert rates and trade anomalies instead of raw volume |
| Random splits on time-ordered data leak future information | [30] | Out-of-time backtest: train on earlier quarters (e.g. 2020–2024), score unseen quarters (e.g. 2025–2026); EFSA and FAOSTAT lagged at least one year |
| Accuracy and ROC curves mislead when alerts are rare | [31] | Recall@Top-K% of routes, total alert volume captured in the top K%, lift over the history-only baseline, and calibrated low/medium/high risk tiers |
| Accuracy collapses on unseen product–country pairs | [6] | Report results separately for routes with and without past alerts |
| Gains over trivial baselines are often small | [13] | Add Eurostat, EFSA and FAOSTAT one at a time and report the lift each adds |
| Explaining a risk score builds trust | [10] | SHAP explanations for flagged routes |
| The EU reviews high-risk import lists at least every six months | [25] | Quarterly scoring as a mid-cycle warning |

Two construction rules from the team audit keep the evaluation honest. The negative class is built only from active import routes (Eurostat volume above zero in the trailing four quarters), not from every country × product pair, which would add impossible routes and inflate scores. EFSA and FAOSTAT are left-joined onto the trade spine, with missing years carried forward and flagged.

These choices make the result defensible either way: if the enriched rankings beat the history-only ranking on unseen quarters, the answer to the research question is yes; if not, that is evidence that alerts for these routes follow inspection history.

## 7. References (IEEE), with where each was found

Each entry was checked on 5–6 December 2026 against the page linked after it (publisher, repository, PubMed Central or official site). Details marked "not shown" were not on the page that could be opened and should be completed before submission.

[1] H. J. P. Marvin, G. A. Kleter, A. Prandini, S. Dekkers, and D. J. Bolton, "Early identification systems for emerging foodborne hazards," *Food Chem. Toxicol.*, vol. 47, no. 5, pp. 915–926, 2009, doi: 10.1016/j.fct.2007.12.021. Found: Università Cattolica repository.

[2] G. A. Kleter, A. Prandini, L. Filippi, and H. J. P. Marvin, "Identification of potentially emerging food safety issues by analysis of reports published by the European Community's Rapid Alert System for Food and Feed (RASFF) during a four-year period," *Food Chem. Toxicol.*, vol. 47, no. 5, pp. 932–950, 2009. Found: Wageningen record via SIDALC.

[3] European Food Safety Authority, "Development and implementation of a system for the early identification of emerging risks in food and feed," *EFSA J.*, vol. 8, no. 10, Art. no. 1888, 2010, doi: 10.2903/j.efsa.2010.1888. Found: PubMed Central.

[4] A. Kowalska and L. Manning, "Using the Rapid Alert System for Food and Feed: Potential benefits and problems on data interpretation," *Crit. Rev. Food Sci. Nutr.*, vol. 61, no. 6, 2021. Found: Royal Agricultural University repository; volume and issue from British Library record.

[5] M. Pigłowski, "The Rapid Alert System for Food and Feed (RASFF). The place in scientific research, limitations and possibilities of data use," *Sci. Pap. Silesian Univ. Technol., Organ. Manag. Ser.*, no. 216, pp. 435–453, 2025, doi: 10.29119/1641-3466.2025.216.27. Found: publisher PDF.

[6] Y. Bouzembrak and H. J. P. Marvin, "Prediction of food fraud type using data from Rapid Alert System for Food and Feed (RASFF) and Bayesian network modelling," *Food Control*, vol. 61, pp. 180–187, 2016, doi: 10.1016/j.foodcont.2015.09.026. Found: Wageningen University research portal.

[7] H. J. P. Marvin, Y. Bouzembrak, E. M. Janssen, H. J. van der Fels-Klerx, E. D. van Asselt, and G. A. Kleter, "A holistic approach to food safety risks: Food fraud as an example," *Food Res. Int.*, vol. 89, pp. 463–470, 2016, doi: 10.1016/j.foodres.2016.08.028. Found: Wageningen University research portal.

[8] Y. Bouzembrak and H. J. P. Marvin, "Impact of drivers of change, including climatic factors, on the occurrence of chemical food safety hazards in fruits and vegetables: A Bayesian Network approach," *Food Control*, vol. 97, pp. 67–76, 2019, doi: 10.1016/j.foodcont.2018.10.021. Found: FAO AGRIS.

[9] A. Nogales, R. Díaz-Morón, and Á. J. García-Tejedor, "A comparison of neural and non-neural machine learning models for food safety risk prediction with European Union RASFF data," *Food Control*, vol. 134, Art. no. 108697, 2022, doi: 10.1016/j.foodcont.2021.108697. Found: Universidad Francisco de Vitoria repository; preprint on arXiv.

[10] O. F. Sari, M. Bader-El-Den, C. Leadley, R. Esmeli, A. Mohasseb, and V. Ince, "AI-driven food safety risk prediction: A transformer-based approach with RASFF database," *Br. Food J.*, 2025, doi: 10.1108/BFJ-10-2024-1072. Found: University of Portsmouth research portal.

[11] N. Liu, Y. Bouzembrak, L. M. van den Bulk, A. Gavai, L. J. van den Heuvel, and H. J. P. Marvin, "Automated food safety early warning system in the dairy supply chain using machine learning," *Food Control*, vol. 136, Art. no. 108872, 2022. Found: Wageningen open-access PDF.

[12] E. M. Buğdalı, U. Güçlü, and Ö. Güçlü Üstündağ, "Deep learning for systemic food safety analytics: Forecasting RASFF notifications and interpreting risk drivers," *Eur. Food Res. Technol.*, vol. 252, no. 2, 2026, doi: 10.1007/s00217-025-04977-7. Found: Radboud repository; abstract on Springer; data on Figshare.

[13] S. Radhakrishnan and V. Vijayarajan, "Temporal stability analysis and regime-based risk intelligence framework for European food safety: A comprehensive machine learning approach," *Front. Sustain. Food Syst.*, vol. 10, 2026, doi: 10.3389/fsufs.2026.1864233. Found: Frontiers.

[14] D. Wang, W. Chen, H. Zhou, and W. Zhou, "Leveraging AI for fine-grained food safety risk forecasting in sparse data conditions," arXiv:2608.01767, Aug. 2026. Found: arXiv.

[15] M. Pigłowski and M. Niewczas-Dobrowolska, "Hazards in products of plant origin reported in the Rapid Alert System for Food and Feed (RASFF) from 1998 to 2020," *Sustainability*, vol. 15, no. 10, Art. no. 8091, 2023, doi: 10.3390/su15108091. Found: MDPI.

[16] M. Pigłowski, "Notifications on pesticide residues in the Rapid Alert System for Food and Feed (RASFF)," *Int. J. Environ. Res. Public Health*, vol. 19, no. 14, Art. no. 8525, 2022, doi: 10.3390/ijerph19148525. Found: PubMed Central.

[17] M. Pigłowski, B. Mockevičienė, and M. Śmiechowska, "Border rejections reported in the Rapid Alert System for Food and Feed (RASFF) in 2008–2023: Identification of hazards and overview of their potential health implications," *Sustainability*, vol. 17, no. 7, Art. no. 2923, 2025, doi: 10.3390/su17072923. Found: MDPI.

[18] Y. Zhang, E. Wells, and J. Chen, "Appendix G: Analyzing food safety alerts in European Union Rapid Alerts Systems for Food and Feed," in *Institute of Medicine, Ensuring Safe Foods and Medical Products Through Stronger Regulatory Systems Abroad*. Washington, DC, USA: National Academies Press, 2012, doi: 10.17226/13296. Found: National Academies.

[19] European Food Safety Authority, "Collection and routine analysis of import surveillance data with a view to identification of emerging risks," *EFSA J.*, pub. 1531 (year not shown). Found: EFSA.

[20] M. Jaud, O. Cadot, and A. Suwa-Eisenmann, "Do food scares explain supplier concentration? An analysis of EU agri-food imports," *Eur. Rev. Agric. Econ.*, vol. 40, no. 5, pp. 873–890, 2013, doi: 10.1093/erae/jbs038. Found: RERO DOC.

[21] M.-A. Jouanjean, J.-C. Maur, and B. Shepherd, "Reputation matters: Spillover effects for developing countries in the enforcement of US food safety measures," *Food Policy*, vol. 55, pp. 81–91, 2015, doi: 10.1016/j.foodpol.2015.06.001. Found: EconPapers.

[22] M. Beestermöller, A.-C. Disdier, and L. Fontagné, "Impact of European food safety border inspections on agri-food exports: Evidence from Chinese firms," *China Econ. Rev.*, vol. 48, pp. 66–82, 2018, doi: 10.1016/j.chieco.2017.11.004. Found: EconPapers.

[23] K. Baylis, L. Nogueira, and K. Pace, "Food import refusals: Evidence from the European Union," *Amer. J. Agric. Econ.*, vol. 93, no. 2, pp. 566–572, 2010 (issue dated 2011 by some indexes; confirm). Found: EconBiz.

[24] European Food Safety Authority, P. Medina Pastor, L. Carrasco Cabrera, G. Di Piazza, and C. González Ciria, "The 2024 European Union report on pesticide residues in food," *EFSA J.*, vol. 24, no. 5, Art. no. e10054, 2026, doi: 10.2903/j.efsa.2026.10054. Found: EFSA news release and report PDF copy.

[25] Commission Implementing Regulation (EU) 2019/1793 on the temporary increase of official controls and emergency measures governing the entry into the Union of certain goods from certain third countries, as amended, e.g. by Implementing Regulation (EU) 2026/194. Found: EUR-Lex, 2026/194. Article 12 (lists reviewed at least every six months): legislation.gov.uk.

[26] R. Wolniak and W. W. Grebski, "Food safety in the European Union: A comparative assessment based on RASFF notifications, pesticide residues, and food waste indicators," *Foods*, vol. 14, no. 14, Art. no. 2501, 2025, doi: 10.3390/foods14142501. Found: MDPI; full text on PubMed Central.

[27] Food and Agriculture Organization of the United Nations, "FAOSTAT: Pesticides Use" and "Pesticides use and trade, 1990–2023," data release, Jul. 2025. Found: FAO. The team's file runs to 2024, from a later release.

[28] Eurostat, "EU trade since 1988 by HS2-4-6 and CN8 (DS-045409)," Comext. Found: Eurostat international trade database; API query recorded in `02_Eurostat_Ingestion.ipynb`.

[29] European Commission, "Rapid Alert System for Food and Feed (RASFF)" and RASFF Window. Found: European Commission food safety site, which states that the public search covers 2020 and later.

[30] H. Hewamalage, K. Ackermann, and C. Bergmeir, "Forecast evaluation for data scientists: Common pitfalls and best practices," *Data Min. Knowl. Discov.*, vol. 37, pp. 788–832, 2023, doi: 10.1007/s10618-022-00894-5. Found: Springer PDF.

[31] T. Saito and M. Rehmsmeier, "The precision-recall plot is more informative than the ROC plot when evaluating binary classifiers on imbalanced datasets," *PLoS ONE*, vol. 10, no. 3, Art. no. e0118432, 2015, doi: 10.1371/journal.pone.0118432. Found: PubMed Central.

[32] K. Stadler, "The country converter coco – a Python package for converting country names between different classification schemes," *J. Open Source Softw.*, vol. 2, no. 16, Art. no. 332, 2017, doi: 10.21105/joss.00332. Found: JOSS.

[33] European Commission, "RASFF notifications pre-2021 public information" (XLSX), data.europa.eu, 2021. Found: download URL recorded in `notebooks/raw_rasff.ipynb`; the same file is the source named in [15] and [16].

[34] L. Raszka, O. Grycz, and Š. Vilamová, "Data and code for: Do RASFF notifications measure risk or scrutiny? EU increased official controls on food of non-animal origin, 2010–2026," Zenodo, v2, Dec. 2026, doi: 10.5281/zenodo.24742861. Accompanying article submitted to *Food Control*. Found: Zenodo.

[35] European Commission, "HOLiFOOD: Holistic approach for tackling food systems risks in a changing global environment," Horizon Europe grant 101059813, 2022–2026. Found: CORDIS.

[36] N. Kizililsoley et al., "Food safety trends across Europe: Insights from the 392-million-entry CompreHensive European Food Safety (CHEFS) database," arXiv:2507.13802, 2025. Found: arXiv; code on GitHub.
