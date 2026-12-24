"""Unit and Integration Test Runner

This module provides pytest-compatible test runners for the Janus game core modules.
Run with: python tests/test_runner.py OR python -m tests.test_runner
"""

import subprocess
import sys


def run_tests() -> bool:
    """Run all unit and integration tests with pytest."""
    
    try:
        # Run unit tests from game directory
        code = subprocess.run(
            [sys.executable, "-m", "pytest", 
             "./tests/unit/", 
             "-v", "--tb=short"],
            capture_output=True,
            text=True,
            timeout=300
        )
        
        if code.returncode != 0:
            print("FAIL Unit tests failed:")
            print(code.stdout)
            print(code.stderr)
            return False
        
        # Run integration tests  
        code = subprocess.run(
            [sys.executable, "-m", "pytest", 
             "./tests/integration/", 
             "-v", "--tb=short"],
            capture_output=True,
            text=True,
            timeout=300
        )
        
        if code.returncode != 0:
            print("FAIL Integration tests failed:")
            print(code.stdout)
            print(code.stderr)
            return False
        
        print("PASS All unit and integration tests passed")
        return True
    
    except subprocess.TimeoutExpired:
        print("WARN Tests timed out")
        return False
    except Exception as e:
        print(f"FAIL Test runner error: {e}")
        return False


if __name__ == "__main__":
    success = run_tests()
    sys.exit(0 if success else 1)
