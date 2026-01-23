import React, { useState, useEffect, useRef } from 'react';
import { Play, Pause, RotateCcw, Clock as ClockIcon, Timer, Watch, Edit2, Check } from 'lucide-react';

const Clock = () => {
    const [mode, setMode] = useState('clock'); // 'clock', 'timer', 'stopwatch'
    const [time, setTime] = useState(new Date());

    // Timer state
    const [timerDuration, setTimerDuration] = useState(5 * 60); // 5 minutes default
    const [timeLeft, setTimeLeft] = useState(5 * 60);
    const [timerRunning, setTimerRunning] = useState(false);
    const [isEditingTimer, setIsEditingTimer] = useState(false);
    const [editInput, setEditInput] = useState("");

    // Ref to access latest duration inside effect closure
    const timerDurationRef = useRef(timerDuration);
    useEffect(() => {
        timerDurationRef.current = timerDuration;
    }, [timerDuration]);

    // Stopwatch state
    const [stopwatchTime, setStopwatchTime] = useState(0);
    const [stopwatchRunning, setStopwatchRunning] = useState(false);

    const [isHovered, setIsHovered] = useState(false);

    // PPT Integration Listener
    useEffect(() => {
        if (window.versions && window.versions.onPPTStatusChange) {
            const removeListener = window.versions.onPPTStatusChange((status) => {
                if (status === 'started') {
                    // Force switch to timer mode and start
                    setMode('timer');
                    setTimeLeft(timerDurationRef.current);
                    setTimerRunning(true);
                }
            });
            return () => {
                // Cleanup listener if available
                if (removeListener && typeof removeListener === 'function') {
                    removeListener();
                }
            };
        }
    }, []); // Run once on mount

    // Clock Update
    useEffect(() => {
        if (mode === 'clock') {
            const timer = setInterval(() => setTime(new Date()), 1000);
            return () => clearInterval(timer);
        }
    }, [mode]);

    // Timer Logic
    useEffect(() => {
        let interval;
        if (mode === 'timer' && timerRunning && timeLeft > 0) {
            interval = setInterval(() => {
                setTimeLeft((prev) => prev - 1);
            }, 1000);
        } else if (timeLeft === 0) {
            setTimerRunning(false);
        }
        return () => clearInterval(interval);
    }, [mode, timerRunning, timeLeft]);

    // Stopwatch Logic
    useEffect(() => {
        let interval;
        if (mode === 'stopwatch' && stopwatchRunning) {
            interval = setInterval(() => {
                setStopwatchTime((prev) => prev + 10); // 10ms
            }, 10);
        }
        return () => clearInterval(interval);
    }, [mode, stopwatchRunning]);

    const formatTime = (date) => {
        return date.toLocaleTimeString('en-US', { hour12: false });
    };

    const formatDuration = (seconds) => {
        const mins = Math.floor(seconds / 60);
        const secs = seconds % 60;
        return `${mins.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
    };

    const formatStopwatch = (ms) => {
        const mins = Math.floor(ms / 60000);
        const secs = Math.floor((ms % 60000) / 1000);
        const centis = Math.floor((ms % 1000) / 10);
        return `${mins.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}.${centis.toString().padStart(2, '0')}`;
    };

    // Handle Edit Timer
    const handleEditTime = () => {
        if (isEditingTimer) {
            // Save
            const parts = editInput.split(':');
            let totalSeconds = 0;
            if (parts.length === 2) {
                totalSeconds = parseInt(parts[0]) * 60 + parseInt(parts[1]);
            } else if (parts.length === 1) {
                totalSeconds = parseInt(parts[0]) * 60;
            }

            if (!isNaN(totalSeconds) && totalSeconds > 0) {
                setTimerDuration(totalSeconds);
                setTimeLeft(totalSeconds);
            }
            setIsEditingTimer(false);
        } else {
            // Start Editing
            const mins = Math.floor(timerDuration / 60);
            const secs = timerDuration % 60;
            setEditInput(`${mins}:${secs.toString().padStart(2, '0')}`);
            setIsEditingTimer(true);
            setTimerRunning(false);
        }
    };

    // Drag region style - Main container is always draggable
    const dragStyle = {
        WebkitAppRegion: 'drag',
    };

    return (
        <div
            style={{
                display: 'flex',
                flexDirection: 'column',
                justifyContent: 'flex-start', // Prevent jumping by aligning to top
                alignItems: 'center',
                paddingTop: '10px', // Fixed offset from top
                height: '100vh',
                width: '100vw',
                userSelect: 'none',
                ...dragStyle
            }}
            onMouseEnter={() => setIsHovered(true)}
            onMouseLeave={() => setIsHovered(false)}
        >
            <div style={{
                background: 'rgba(0, 0, 0, 0.65)',
                color: 'white',
                padding: '10px 20px',
                borderRadius: '16px',
                backdropFilter: 'blur(8px)',
                boxShadow: '0 4px 20px rgba(0,0,0,0.3)',
                border: '1px solid rgba(255,255,255,0.15)',
                display: 'flex',
                flexDirection: 'column',
                alignItems: 'center',
                gap: '5px',
                transition: 'all 0.3s ease',
                minWidth: '140px',
                cursor: 'default'
            }}>

                {/* Main Display */}
                <div
                    onClick={() => { if (mode === 'timer') handleEditTime() }}
                    title={mode === 'timer' ? "Click to edit time" : ""}
                    style={{
                        fontSize: mode === 'stopwatch' ? '2rem' : '2.5rem',
                        fontWeight: 'bold',
                        fontFamily: 'monospace',
                        lineHeight: 1,
                        cursor: mode === 'timer' ? 'pointer' : 'default',
                        display: 'flex',
                        alignItems: 'center',
                        gap: '8px',
                        WebkitAppRegion: mode === 'timer' ? 'no-drag' : 'undefined', // Allow click only in timer mode
                    }}
                >
                    {isEditingTimer ? (
                        <input
                            autoFocus
                            value={editInput}
                            onChange={(e) => setEditInput(e.target.value)}
                            onKeyDown={(e) => { if (e.key === 'Enter') handleEditTime() }}
                            onBlur={() => handleEditTime()}
                            style={{
                                background: 'transparent',
                                border: 'none',
                                borderBottom: '1px solid white',
                                color: 'white',
                                fontSize: '2.5rem',
                                fontFamily: 'monospace',
                                width: '120px',
                                textAlign: 'center',
                                outline: 'none'
                            }}
                        />
                    ) : (
                        <>
                            {mode === 'clock' && formatTime(time)}
                            {mode === 'timer' && formatDuration(timeLeft)}
                            {mode === 'stopwatch' && formatStopwatch(stopwatchTime)}
                        </>
                    )}
                </div>

                {/* Controls (Visible on Hover) */}
                {!isEditingTimer && (
                    <div style={{
                        display: isHovered ? 'flex' : 'none',
                        gap: '10px',
                        marginTop: '5px',
                        animation: 'fadeIn 0.2s',
                        WebkitAppRegion: 'no-drag'
                    }}>
                        {/* Mode Switchers */}
                        <div style={{ display: 'flex', gap: '5px', borderRight: '1px solid rgba(255,255,255,0.2)', paddingRight: '10px' }}>
                            <button onClick={() => setMode('clock')} title="Clock" style={btnStyle(mode === 'clock')}><ClockIcon size={16} /></button>
                            <button onClick={() => setMode('timer')} title="Timer" style={btnStyle(mode === 'timer')}><Timer size={16} /></button>
                            <button onClick={() => setMode('stopwatch')} title="Stopwatch" style={btnStyle(mode === 'stopwatch')}><Watch size={16} /></button>
                        </div>

                        {/* Action Buttons */}
                        {mode !== 'clock' && (
                            <div style={{ display: 'flex', gap: '5px' }}>
                                <button
                                    onClick={() => mode === 'timer' ? setTimerRunning(!timerRunning) : setStopwatchRunning(!stopwatchRunning)}
                                    style={btnStyle(false)}
                                >
                                    {(mode === 'timer' ? timerRunning : stopwatchRunning) ? <Pause size={16} /> : <Play size={16} />}
                                </button>
                                <button
                                    onClick={() => {
                                        if (mode === 'timer') {
                                            setTimerRunning(false);
                                            setTimeLeft(timerDuration);
                                        } else {
                                            setStopwatchRunning(false);
                                            setStopwatchTime(0);
                                        }
                                    }}
                                    style={btnStyle(false)}
                                >
                                    <RotateCcw size={16} />
                                </button>
                            </div>
                        )}
                    </div>
                )}

                {/* Timer Presets (Only in Timer Mode + Not Running + Not Editing) */}
                {mode === 'timer' && isHovered && !timerRunning && !isEditingTimer && (
                    <div style={{ display: 'flex', gap: '5px', marginTop: '5px' }}>
                        {[1, 5, 10, 15].map(min => (
                            <button
                                key={min}
                                onClick={(e) => {
                                    e.stopPropagation();
                                    setTimerDuration(min * 60);
                                    setTimeLeft(min * 60);
                                }}
                                style={{ ...btnStyle(false), fontSize: '0.8rem', padding: '2px 6px' }}
                            >
                                {min}m
                            </button>
                        ))}
                    </div>
                )}
            </div>
            <style>{`
        @keyframes fadeIn {
          from { opacity: 0; transform: translateY(-5px); }
          to { opacity: 1; transform: translateY(0); }
        }
      `}</style>
        </div>
    );
};

const btnStyle = (active) => ({
    background: active ? 'rgba(255,255,255,0.2)' : 'transparent',
    border: 'none',
    color: active ? '#fff' : 'rgba(255,255,255,0.7)',
    cursor: 'pointer',
    padding: '4px',
    borderRadius: '4px',
    display: 'flex',
    alignItems: 'center',
    justifyContent: 'center',
    transition: 'background 0.2s'
});

export default Clock;
