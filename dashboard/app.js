
// =====================================================
// WIND ENERGY ANALYTICS
// Dynamic Dashboard Engine
// Developed by Fatih Demirtas
// =====================================================

"use strict";


// 1. CONFIGURATION

const RATED_CAPACITY = 850;

const COLORS = {
    primary: "#2dd4bf",
    secondary: "#38bdf8",
    purple: "#a78bfa",
    orange: "#fb923c",
    warning: "#fbbf24",
    danger: "#f87171",
    muted: "#94a3b8",
    grid: "#26394f",
    text: "#f1f5f9"
};

const FILES = [
    "kpi_summary",
    "daily_performance",
    "monthly_performance",
    "yearly_performance",
    "power_curve",
    "temperature_monitoring",
    "temperature_summary",
    "sensor_anomalies",
    "data_quality_summary",
    "monthly_data_quality",
    "time_gaps"
];

const PAGE_INFO = {
    overview: [
        "Executive Overview",
        "Wind turbine performance and operational analytics"
    ],
    performance: [
        "Turbine Performance",
        "Wind speed, power curve and rotational performance"
    ],
    condition: [
        "Condition Monitoring",
        "Mechanical component and sensor temperature analysis"
    ],
    quality: [
        "Data Quality",
        "SCADA completeness, anomalies and missing measurements"
    ]
};

const DATA = {};

let selectedYear = "all";
let activePage = "overview";
let ready = false;


// 2. HELPER FUNCTIONS

const $ = id => document.getElementById(id);

function number(value) {
    if (
        value === null ||
        value === undefined ||
        value === ""
    ) {
        return null;
    }

    const result = Number(value);

    return Number.isFinite(result) ? result : null;
}

function format(value, decimals = 0) {
    const n = number(value);

    if (n === null) return "N/A";

    return n.toLocaleString("en-US", {
        minimumFractionDigits: decimals,
        maximumFractionDigits: decimals
    });
}

function sum(rows, column) {
    return rows.reduce(
        (total, row) => total + (number(row[column]) ?? 0),
        0
    );
}

function sumNullable(rows, column) {
    const values = rows
        .map(row => number(row[column]))
        .filter(value => value !== null);

    return values.length
        ? values.reduce((a, b) => a + b, 0)
        : null;
}

function maxValue(rows, column) {
    const values = rows
        .map(row => number(row[column]))
        .filter(value => value !== null);

    return values.length ? Math.max(...values) : null;
}

function ratio(numerator, denominator) {
    return denominator > 0 && numerator !== null
        ? numerator / denominator
        : null;
}

function percent(value, decimals = 2) {
    return value === null
        ? "N/A"
        : `${format(value, decimals)}%`;
}

function setText(id, value) {
    $(id).textContent = value;
}

function filterYear(rows) {
    return selectedYear === "all"
        ? rows
        : rows.filter(
            row => String(row.year) === selectedYear
        );
}

function isTrue(value) {
    return value === true ||
        ["true", "t", "1"].includes(
            String(value).toLowerCase()
        );
}

function values(rows, column) {
    return rows.map(row => number(row[column]));
}

function labels(rows, column) {
    return rows.map(row => String(row[column]));
}


// 3. CSV DATA LOADING

function loadCSV(filename) {
    return new Promise((resolve, reject) => {
        Papa.parse(`data/${filename}.csv`, {
            download: true,
            header: true,
            dynamicTyping: true,
            skipEmptyLines: "greedy",

            complete: result => {
                if (result.errors.length) {
                    reject(
                        new Error(
                            `${filename}: ${result.errors[0].message}`
                        )
                    );
                    return;
                }

                resolve(result.data);
            },

            error: reject
        });
    });
}

async function loadData() {
    await Promise.all(
        FILES.map(async filename => {
            DATA[filename] = await loadCSV(filename);

            console.log(
                `[OK] ${filename}:`,
                DATA[filename].length,
                "rows"
            );
        })
    );
}


// 4. PLOTLY CHART ENGINE

const PLOT_CONFIG = {
    responsive: true,
    displaylogo: false,
    scrollZoom: false,
    modeBarButtonsToRemove: [
        "lasso2d",
        "select2d"
    ],
    toImageButtonOptions: {
        format: "png",
        filename: "wind_energy_analysis",
        scale: 2
    }
};

function baseLayout() {
    return {
        autosize: true,
        paper_bgcolor: "transparent",
        plot_bgcolor: "transparent",

        font: {
            family: "Inter, Arial, sans-serif",
            color: COLORS.muted,
            size: 11
        },

        margin: {
            l: 60,
            r: 25,
            t: 15,
            b: 55
        },

        hovermode: "closest",

        hoverlabel: {
            bgcolor: "#1e3045",
            bordercolor: COLORS.grid,
            font: { color: COLORS.text }
        },

        legend: {
            orientation: "h",
            x: 0,
            y: 1.12,
            font: { size: 11 }
        },

        xaxis: {
            gridcolor: COLORS.grid,
            zerolinecolor: COLORS.grid,
            automargin: true
        },

        yaxis: {
            gridcolor: COLORS.grid,
            zerolinecolor: COLORS.grid,
            automargin: true
        }
    };
}

function plot(id, traces, options = {}) {
    const base = baseLayout();

    const layout = {
        ...base,
        ...options,
        margin: {
            ...base.margin,
            ...options.margin
        },
        xaxis: {
            ...base.xaxis,
            ...options.xaxis
        },
        yaxis: {
            ...base.yaxis,
            ...options.yaxis
        }
    };

    return Plotly.react(
        $(id),
        traces,
        layout,
        PLOT_CONFIG
    );
}

function line(name, x, y, color, extra = {}) {
    return {
        type: "scatter",
        mode: "lines",
        name,
        x,
        y,
        connectgaps: false,
        line: {
            color,
            width: 2
        },
        ...extra
    };
}

function bar(name, x, y, color, extra = {}) {
    return {
        type: "bar",
        name,
        x,
        y,
        marker: { color },
        ...extra
    };
}


// 5. KPI CALCULATIONS

function calculateKPIs() {
    const rows = filterYear(DATA.daily_performance);

    const production = sumNullable(
        rows, "production_mwh"
    );

    const netEnergy = sumNullable(
        rows, "net_energy_mwh"
    );

    const expected = sum(rows, "expected_records");
    const recorded = sum(rows, "total_records");
    const accepted = sum(rows, "accepted_power_records");
    const flagged = sum(rows, "flagged_records");

    const windSum = sum(rows, "wind_speed_sum");
    const windCount = sum(rows, "valid_wind_records");

    const capacity = ratio(
        production === null ? null : production * 1000,
        RATED_CAPACITY * accepted / 6
    );

    const coverage = ratio(recorded, expected);
    const anomalyRate = ratio(flagged, recorded);

    return {
        production,
        netEnergy,
        expected,
        recorded,
        missing: expected - recorded,
        accepted,
        flagged,

        capacity: capacity === null
            ? null : capacity * 100,

        coverage: coverage === null
            ? null : coverage * 100,

        anomalyRate: anomalyRate === null
            ? null : anomalyRate * 100,

        windSpeed: ratio(windSum, windCount),

        peakPower: maxValue(rows, "peak_power_kw")
    };
}


// 6. EXECUTIVE OVERVIEW

function renderOverview() {
    const kpi = calculateKPIs();

    const annual = filterYear(DATA.yearly_performance);
    const monthly = filterYear(DATA.monthly_performance);

    setText(
        "kpi-energy",
        format(kpi.production, 2)
    );

    setText(
        "kpi-capacity",
        percent(kpi.capacity)
    );

    setText(
        "kpi-coverage",
        percent(kpi.coverage)
    );

    setText(
        "kpi-wind",
        format(kpi.windSpeed, 2)
    );

    setText(
        "kpi-net-energy",
        format(kpi.netEnergy, 2)
    );

    setText(
        "kpi-peak",
        format(kpi.peakPower, 2)
    );


    // Annual energy production

    plot("annual-energy", [
        bar(
            "Production",
            labels(annual, "year"),
            values(annual, "production_mwh"),
            annual.map(row =>
                number(row.data_coverage_pct) < 80
                    ? COLORS.muted
                    : COLORS.primary
            ),
            {
                hovertemplate:
                    "%{x}<br>%{y:,.2f} MWh<extra></extra>"
            }
        )
    ], {
        xaxis: {
            type: "category",
            title: "Year"
        },
        yaxis: {
            title: "Energy (MWh)"
        }
    });


    // Monthly energy production

    plot("monthly-energy", [
        line(
            "Production",
            labels(monthly, "month_start"),
            values(monthly, "production_mwh"),
            COLORS.primary,
            {
                fill: "tozeroy",
                fillcolor: "rgba(45,212,191,0.08)"
            }
        )
    ], {
        xaxis: { type: "date" },
        yaxis: { title: "Energy (MWh)" }
    });


    // Data coverage donut

    plot("coverage-donut", [{
        type: "pie",
        labels: ["Recorded", "Missing"],
        values: [kpi.recorded, kpi.missing],
        hole: 0.72,
        sort: false,
        textinfo: "percent",
        marker: {
            colors: [
                COLORS.primary,
                COLORS.warning
            ]
        },
        hovertemplate:
            "%{label}: %{value:,}<extra></extra>"
    }], {
        margin: { l: 15, r: 15, t: 15, b: 35 },

        legend: {
            orientation: "h",
            x: 0,
            y: -0.08
        },

        annotations: [{
            text: percent(kpi.coverage),
            x: 0.5,
            y: 0.5,
            showarrow: false,
            font: {
                size: 23,
                color: COLORS.text
            }
        }]
    });


    // Capacity factor trend

    plot("capacity-trend", [
        line(
            "Observed Capacity Factor",
            labels(monthly, "month_start"),
            values(
                monthly,
                "observed_capacity_factor_pct"
            ),
            COLORS.secondary
        )
    ], {
        xaxis: { type: "date" },
        yaxis: {
            title: "Capacity Factor (%)",
            rangemode: "tozero"
        }
    });
}


// 7. TURBINE PERFORMANCE

function renderPerformance() {
    const curve = DATA.power_curve.filter(
        row => isTrue(row.sufficient_samples)
    );

    const x = values(curve, "wind_speed_bin");

    const monthly = filterYear(DATA.monthly_performance);


    // Observed power curve

    plot("power-curve", [

        line(
            "P10",
            x,
            values(curve, "p10_power_kw"),
            "rgba(56,189,248,0.3)",
            { showlegend: false }
        ),

        line(
            "P10–P90 Range",
            x,
            values(curve, "p90_power_kw"),
            "rgba(56,189,248,0.3)",
            {
                fill: "tonexty",
                fillcolor: "rgba(56,189,248,0.12)"
            }
        ),

        line(
            "Average Power",
            x,
            values(curve, "avg_power_kw"),
            COLORS.primary,
            { mode: "lines+markers" }
        ),

        line(
            "Median Power",
            x,
            values(curve, "median_power_kw"),
            COLORS.secondary
        ),

        line(
            "Rated Capacity",
            x,
            x.map(() => RATED_CAPACITY),
            COLORS.warning,
            {
                line: {
                    color: COLORS.warning,
                    width: 2,
                    dash: "dash"
                }
            }
        )

    ], {
        margin: { t: 45 },
        xaxis: { title: "Wind Speed Bin (m/s)" },
        yaxis: { title: "Power (kW)" }
    });


    // Wind speed distribution - all available bins

    plot("wind-distribution", [
        bar(
            "Measurements",
            values(DATA.power_curve, "wind_speed_bin"),
            values(DATA.power_curve, "sample_count"),
            COLORS.primary
        )
    ], {
        xaxis: { title: "Wind Speed (m/s)" },
        yaxis: { title: "Paired Samples (valid wind + accepted power)" },
        bargap: 0.05
    });


    // Rotor and generator RPM

    plot("rpm-chart", [

        line(
            "Rotor RPM",
            x,
            values(curve, "avg_rotor_rpm"),
            COLORS.primary
        ),

        line(
            "Generator RPM",
            x,
            values(curve, "avg_generator_rpm"),
            COLORS.secondary,
            { yaxis: "y2" }
        )

    ], {
        margin: { r: 65, t: 40 },

        xaxis: {
            title: "Wind Speed (m/s)"
        },

        yaxis: {
            title: "Rotor RPM"
        },

        yaxis2: {
            title: "Generator RPM",
            overlaying: "y",
            side: "right",
            showgrid: false
        }
    });


    // Monthly wind speed and power

    const months = labels(monthly, "month_start");

    plot("wind-power-trend", [

        line(
            "Average Wind Speed",
            months,
            values(monthly, "avg_wind_speed_ms"),
            COLORS.secondary
        ),

        line(
            "Average Power",
            months,
            values(monthly, "avg_power_kw"),
            COLORS.primary,
            { yaxis: "y2" }
        )

    ], {
        margin: { r: 65, t: 40 },

        xaxis: { type: "date" },

        yaxis: {
            title: "Wind Speed (m/s)"
        },

        yaxis2: {
            title: "Power (kW)",
            overlaying: "y",
            side: "right",
            showgrid: false
        }
    });
}


// 8. CONDITION MONITORING

function renderCondition() {
    const temperature = filterYear(
        DATA.temperature_monitoring
    );

    // Join to the complete calendar to preserve
    // missing days as gaps rather than zero values.

    const lookup = new Map(
        temperature.map(row => [String(row.date), row])
    );

    const rows = filterYear(DATA.daily_performance)
        .map(row =>
            lookup.get(String(row.date)) ||
            { date: row.date }
        );

    const dates = labels(rows, "date");


    // Gearbox temperature trends

    plot("gearbox-temperature", [

        line(
            "Gearbox Oil",
            dates,
            values(rows, "avg_gear_oil_temp"),
            COLORS.orange
        ),

        line(
            "Gearbox Bearing",
            dates,
            values(rows, "avg_gear_bearing_temp"),
            COLORS.primary
        ),

        line(
            "Ambient Temperature",
            dates,
            values(rows, "avg_environment_temp"),
            COLORS.secondary
        )

    ], {
        margin: { t: 45 },
        xaxis: { type: "date" },
        yaxis: { title: "Temperature (°C)" }
    });


    // Generator temperature trends

    plot("generator-temperature", [

        line(
            "Generator Phase 1",
            dates,
            values(rows, "avg_generator_phase1_temp"),
            COLORS.primary
        ),

        line(
            "Generator Phase 2",
            dates,
            values(rows, "avg_generator_phase2_temp"),
            COLORS.orange
        ),

        line(
            "Generator Phase 3",
            dates,
            values(rows, "avg_generator_phase3_temp"),
            COLORS.purple
        ),

        line(
            "Generator Bearing",
            dates,
            values(rows, "avg_generator_bearing_temp"),
            COLORS.secondary
        )

    ], {
        margin: { t: 45 },
        xaxis: { type: "date" },
        yaxis: { title: "Temperature (°C)" }
    });


    // Historical temperature summary

    const summary = DATA.temperature_summary;

    plot("temperature-summary", [

        bar(
            "Average",
            labels(summary, "sensor_name"),
            values(summary, "screened_avg_temp"),
            COLORS.primary
        ),

        bar(
            "P95",
            labels(summary, "sensor_name"),
            values(summary, "screened_p95_temp"),
            COLORS.orange
        )

    ], {
        barmode: "group",
        margin: { b: 110, t: 40 },
        xaxis: { tickangle: -35 },
        yaxis: { title: "Temperature (°C)" }
    });


    // Temperature anomalies by year

    const annualCounts = {};

    filterYear(DATA.yearly_performance).forEach(row => {
        annualCounts[row.year] = 0;
    });

    temperature.forEach(row => {
        annualCounts[row.year] =
            (annualCounts[row.year] || 0) +
            (number(row.temperature_anomaly_count) ?? 0);
    });

    plot("temperature-anomalies", [
        bar(
            "Flagged Records",
            Object.keys(annualCounts),
            Object.values(annualCounts),
            COLORS.danger
        )
    ], {
        xaxis: { type: "category" },
        yaxis: { title: "Flagged Records" }
    });
}


// 9. DATA QUALITY

function renderQuality() {
    const kpi = calculateKPIs();

    const annual = filterYear(DATA.yearly_performance);

    const monthly = filterYear(
        DATA.monthly_data_quality
    );

    setText("quality-records", format(kpi.recorded));
    setText("quality-missing", format(kpi.missing));
    setText("quality-flagged", format(kpi.flagged));

    setText(
        "quality-rate",
        percent(kpi.anomalyRate, 4)
    );


    // Quality issue categories

    const issueFields = {
        "Invalid Wind Speed": "invalid_wind_speed",
        "Invalid Wind StdDev": "invalid_wind_std",
        "Invalid Power": "invalid_power",
        "Invalid Wind Direction": "invalid_wind_direction",
        "Invalid Relative Direction": "invalid_relative_direction",
        "Inconsistent Power Range": "power_range_inconsistent",
        "Temperature Anomaly": "temperature_anomaly"
    };

    const anomalies = filterYear(DATA.sensor_anomalies);

    const issues = Object.entries(issueFields)
        .map(([name, field]) => ({
            name,
            count: anomalies.filter(
                row => isTrue(row[field])
            ).length
        }))
        .sort((a, b) => a.count - b.count);

    plot("quality-issues", [{
        type: "bar",
        orientation: "h",
        x: issues.map(row => row.count),
        y: issues.map(row => row.name),
        marker: { color: COLORS.orange },
        text: issues.map(row => row.count),
        textposition: "auto"
    }], {
        margin: { l: 165 },
        xaxis: { title: "Quality Flags" }
    });


    // Annual coverage

    plot("annual-coverage", [
        bar(
            "Coverage",
            labels(annual, "year"),
            values(annual, "data_coverage_pct"),
            annual.map(row =>
                number(row.data_coverage_pct) < 80
                    ? COLORS.warning
                    : COLORS.primary
            )
        )
    ], {
        xaxis: { type: "category" },
        yaxis: {
            title: "Coverage (%)",
            range: [0, 105]
        }
    });


    // Monthly coverage

    plot("monthly-coverage", [

        line(
            "Recorded Data Coverage",
            labels(monthly, "month_start"),
            values(monthly, "data_coverage_pct"),
            COLORS.primary
        ),

        line(
            "Usable Power Coverage",
            labels(monthly, "month_start"),
            values(monthly, "usable_power_coverage_pct"),
            COLORS.secondary
        )

    ], {
        margin: { t: 45 },
        xaxis: { type: "date" },
        yaxis: {
            title: "Coverage (%)",
            range: [0, 105]
        }
    });


    // Largest historical gaps

    const tbody = $("gap-table");

    tbody.replaceChildren();

    DATA.time_gaps
        .slice()
        .sort(
            (a, b) =>
                number(b.gap_minutes) -
                number(a.gap_minutes)
        )
        .slice(0, 10)
        .forEach(row => {

            const tr = document.createElement("tr");

            const cells = [
                row.previous_timestamp,
                row.next_timestamp,
                format(row.gap_days, 2),
                format(row.estimated_missing_records)
            ];

            cells.forEach(value => {
                const td = document.createElement("td");
                td.textContent = value ?? "N/A";
                tr.appendChild(td);
            });

            tbody.appendChild(tr);
        });
}


// 10. PAGE NAVIGATION

function updatePeriodNote() {
    const note = $("period-note");
    const kpi = DATA.kpi_summary[0];
    const first = String(kpi.first_timestamp).slice(0, 10);
    const last = String(kpi.last_timestamp).slice(0, 10);

    let text = "";

    if (selectedYear === first.slice(0, 4)) {
        text = `${selectedYear} is a partial year: records start on ${first}.`;
    } else if (selectedYear === last.slice(0, 4)) {
        text = `${selectedYear} is a partial year: records end on ${last}. ` +
            "Winter-only data can inflate the capacity factor.";
    }

    note.textContent = text;
    note.style.display = text ? "block" : "none";
}

function renderActivePage() {
    if (!ready) return;

    updatePeriodNote();

    switch (activePage) {
        case "overview":
            renderOverview();
            break;

        case "performance":
            renderPerformance();
            break;

        case "condition":
            renderCondition();
            break;

        case "quality":
            renderQuality();
            break;
    }
}

function switchPage(page) {
    activePage = page;

    document.querySelectorAll(".page")
        .forEach(section => {
            section.classList.toggle(
                "active",
                section.id === page
            );
        });

    document.querySelectorAll(".nav-item")
        .forEach(button => {
            button.classList.toggle(
                "active",
                button.dataset.page === page
            );
        });

    setText("page-title", PAGE_INFO[page][0]);
    setText("page-subtitle", PAGE_INFO[page][1]);

    renderActivePage();

    window.scrollTo({
        top: 0,
        behavior: "smooth"
    });
}


// 11. YEAR FILTER

function initializeFilters() {
    const years = [
        ...new Set(
            DATA.yearly_performance.map(
                row => String(row.year)
            )
        )
    ].sort();

    years.forEach(year => {
        const option = document.createElement("option");

        option.value = year;
        option.textContent = year;

        $("year-filter").appendChild(option);
    });

    $("year-filter").addEventListener("change", event => {
        selectedYear = event.target.value;
        renderActivePage();
    });

    $("reset-filter").addEventListener("click", () => {
        selectedYear = "all";
        $("year-filter").value = "all";
        renderActivePage();
    });

    document.querySelectorAll(".nav-item")
        .forEach(button => {
            button.addEventListener("click", () => {
                switchPage(button.dataset.page);
            });
        });
}


// 12. INITIALIZATION

async function initializeDashboard() {
    try {
        if (
            typeof Plotly === "undefined" ||
            typeof Papa === "undefined"
        ) {
            throw new Error(
                "Chart or CSV library could not be loaded."
            );
        }

        await loadData();

        initializeFilters();

        ready = true;

        $("loading-status").style.display = "none";

        renderActivePage();

        console.log(
            "Wind Energy Dashboard initialized successfully."
        );

        console.log(
            "Calculated KPIs:",
            calculateKPIs()
        );

        console.log(
            "PostgreSQL reference KPIs:",
            DATA.kpi_summary[0]
        );

    } catch (error) {
        console.error(error);

        setText(
            "loading-status",
            `Dashboard loading failed: ${error.message}`
        );

        $("loading-status").style.color = COLORS.danger;
    }
}

document.addEventListener(
    "DOMContentLoaded",
    initializeDashboard
);
