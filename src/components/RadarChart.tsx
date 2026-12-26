interface RadarAxis {
  label: string;
  value: number; // 0-100
}

interface RadarChartProps {
  axes: RadarAxis[];
  size?: number;
}

/**
 * Clean 6-axis Player Profile Radar chart inspired by Lumichess / Aimchess reports.
 * Zero external chart libraries, crisp SVG scaling, tabular readouts.
 */
export function RadarChart({ axes, size = 250 }: RadarChartProps) {
  const cx = size / 2;
  const cy = size / 2;
  const radius = size * 0.34;
  const count = axes.length;
  const rings = [25, 50, 75, 100];

  const pointAt = (index: number, pct: number) => {
    const angle = (Math.PI * 2 * index) / count - Math.PI / 2;
    const r = (Math.max(8, Math.min(100, pct)) / 100) * radius;
    return {
      x: cx + r * Math.cos(angle),
      y: cy + r * Math.sin(angle),
    };
  };

  const polygonPoints = (pcts: number[]) =>
    pcts
      .map((pct, i) => {
        const p = pointAt(i, pct);
        return `${p.x.toFixed(1)},${p.y.toFixed(1)}`;
      })
      .join(' ');

  const dataPoly = polygonPoints(axes.map((a) => a.value));
  const benchmarkPoly = polygonPoints(axes.map(() => 62));

  return (
    <svg
      viewBox={`0 0 ${size} ${size}`}
      className="w-full max-w-[270px] mx-auto block"
      role="img"
      aria-label="Six-axis chess playstyle radar chart"
    >
      {/* Grid rings */}
      {rings.map((ring) => (
        <polygon
          key={ring}
          points={polygonPoints(axes.map(() => ring))}
          fill="none"
          stroke="rgba(255,255,255,0.09)"
          strokeWidth="1"
        />
      ))}

      {/* Axis spokes */}
      {axes.map((_, i) => {
        const outer = pointAt(i, 100);
        return (
          <line
            key={i}
            x1={cx}
            y1={cy}
            x2={outer.x}
            y2={outer.y}
            stroke="rgba(255,255,255,0.09)"
            strokeWidth="1"
          />
        );
      })}

      {/* Typical club benchmark ring */}
      <polygon
        points={benchmarkPoly}
        fill="none"
        stroke="rgba(148,163,184,0.45)"
        strokeWidth="1.2"
        strokeDasharray="3 3"
      />

      {/* Player polygon */}
      <polygon
        points={dataPoly}
        fill="rgba(34, 197, 94, 0.22)"
        stroke="#22c55e"
        strokeWidth="2"
      />

      {/* Vertex dots & labels */}
      {axes.map((axis, i) => {
        const pt = pointAt(i, axis.value);
        const labelPt = pointAt(i, 128);
        return (
          <g key={axis.label}>
            <circle cx={pt.x} cy={pt.y} r="3.4" fill="#22c55e" />
            <text
              x={labelPt.x}
              y={labelPt.y - 3}
              textAnchor="middle"
              dominantBaseline="middle"
              fill="#cbd5e1"
              fontSize="9.5"
              fontWeight="600"
            >
              {axis.label}
            </text>
            <text
              x={labelPt.x}
              y={labelPt.y + 8}
              textAnchor="middle"
              dominantBaseline="middle"
              fill="#22c55e"
              fontSize="9"
              fontFamily="JetBrains Mono, monospace"
            >
              {axis.value}
            </text>
          </g>
        );
      })}
    </svg>
  );
}
