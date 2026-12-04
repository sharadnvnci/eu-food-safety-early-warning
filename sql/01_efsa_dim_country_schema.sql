--
-- PostgreSQL database dump
--

\restrict rVJB6JmRMSoxdrJL3Bi1hbB5s0NqRQgmZXucZlHDB8tN7Q2vrnPJaM2RobmBvJ4

-- Dumped from database version 19.0
-- Dumped by pg_dump version 19.0

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: dim_country; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dim_country (
    origin_country_iso text NOT NULL,
    iso2_code text,
    m49_code text,
    country_name_en text,
    continent text
);


--
-- Name: dim_country_alias; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dim_country_alias (
    raw_origin text NOT NULL,
    origin_country_iso text
);


--
-- Name: raw_efsa_border_controls; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raw_efsa_border_controls (
    batch_id bigint,
    report_year bigint,
    "Country of origin" text,
    "Food" text,
    "Food name (code) in food classification under Reg. (EC) No. 396" text,
    "Frequency1 (%)" text,
    raw_id integer NOT NULL
);


--
-- Name: raw_efsa_border_controls_raw_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raw_efsa_border_controls_raw_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raw_efsa_border_controls_raw_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raw_efsa_border_controls_raw_id_seq OWNED BY public.raw_efsa_border_controls.raw_id;


--
-- Name: raw_efsa_general_exceedances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raw_efsa_general_exceedances (
    batch_id bigint,
    report_year bigint,
    "Lab Sample Code anonymised" text,
    "Sampling Country" text,
    "Country of Origin" text,
    "Country of Origin Oversea Territory" text,
    "Food Orign Region" text,
    "Food MATRIX Code" text,
    "Food MATRIX Name" text,
    "FoodEx2 based code" text,
    "FoodEx2 based term" text,
    "Baby food sample" text,
    "Food Treatment Description" text,
    "Production Method" text,
    "Organic sample" text,
    "Programme Legal Reference" text,
    "Sampling Strategy" text,
    "Programme Type" text,
    "Samplying Method" text,
    "Samplying Point" text,
    "Substance Code" text,
    "Substance Name" text,
    "Substance Report Code" text,
    "Substance Report Name" text,
    "Status of a.s end of 2024" text,
    "Applicable MRL" text,
    "Result (mg/kg)" text,
    "LOD (mg/kg)" text,
    "LOQ (mg/kg)" text,
    "Result numerically above MRL" text,
    "Result non-nompliant" text,
    "Evaluation" text,
    "Action taken" text,
    "RASFF Notification" text,
    "Lot not released in the market or recall from it" text,
    "Other administrative actions" text,
    raw_id integer NOT NULL
);


--
-- Name: raw_efsa_general_exceedances_raw_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raw_efsa_general_exceedances_raw_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raw_efsa_general_exceedances_raw_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raw_efsa_general_exceedances_raw_id_seq OWNED BY public.raw_efsa_general_exceedances.raw_id;


--
-- Name: raw_efsa_import_exceedances; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raw_efsa_import_exceedances (
    batch_id bigint,
    report_year bigint,
    "Lab Sample Code anonymised" text,
    "Sampling Country" text,
    "Country of Origin" text,
    "Food MATRIX Code" text,
    "Food MATRIX Name" text,
    "FoodEx2 based code" text,
    "FoodEx2 based term" text,
    "Food Treatment Description" text,
    "Production Method" text,
    "Samplying Point" text,
    "Result numerically above MRL" text,
    "Result non-nompliant" text,
    "Evaluation" text,
    raw_id integer NOT NULL
);


--
-- Name: raw_efsa_import_exceedances_raw_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raw_efsa_import_exceedances_raw_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raw_efsa_import_exceedances_raw_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raw_efsa_import_exceedances_raw_id_seq OWNED BY public.raw_efsa_import_exceedances.raw_id;


--
-- Name: raw_efsa_border_controls raw_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_border_controls ALTER COLUMN raw_id SET DEFAULT nextval('public.raw_efsa_border_controls_raw_id_seq'::regclass);


--
-- Name: raw_efsa_general_exceedances raw_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_general_exceedances ALTER COLUMN raw_id SET DEFAULT nextval('public.raw_efsa_general_exceedances_raw_id_seq'::regclass);


--
-- Name: raw_efsa_import_exceedances raw_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_import_exceedances ALTER COLUMN raw_id SET DEFAULT nextval('public.raw_efsa_import_exceedances_raw_id_seq'::regclass);


--
-- Name: dim_country_alias dim_country_alias_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dim_country_alias
    ADD CONSTRAINT dim_country_alias_pkey PRIMARY KEY (raw_origin);


--
-- Name: dim_country dim_country_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dim_country
    ADD CONSTRAINT dim_country_pkey PRIMARY KEY (origin_country_iso);


--
-- Name: raw_efsa_border_controls raw_efsa_border_controls_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_border_controls
    ADD CONSTRAINT raw_efsa_border_controls_pkey PRIMARY KEY (raw_id);


--
-- Name: raw_efsa_general_exceedances raw_efsa_general_exceedances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_general_exceedances
    ADD CONSTRAINT raw_efsa_general_exceedances_pkey PRIMARY KEY (raw_id);


--
-- Name: raw_efsa_import_exceedances raw_efsa_import_exceedances_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_efsa_import_exceedances
    ADD CONSTRAINT raw_efsa_import_exceedances_pkey PRIMARY KEY (raw_id);


--
-- Name: dim_country_alias dim_country_alias_origin_country_iso_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dim_country_alias
    ADD CONSTRAINT dim_country_alias_origin_country_iso_fkey FOREIGN KEY (origin_country_iso) REFERENCES public.dim_country(origin_country_iso);


--
-- PostgreSQL database dump complete
--

\unrestrict rVJB6JmRMSoxdrJL3Bi1hbB5s0NqRQgmZXucZlHDB8tN7Q2vrnPJaM2RobmBvJ4

