import os
import shutil
import subprocess
import fakeredis
redis_conn = fakeredis.FakeStrictRedis()
from urllib.parse import urlparse
from typing import Dict, Any, List

# --- Configuration ---
TEMP_DIR_BASE = "temp_repos"
# Placeholder for the actual API key and URL structure
GEMINI_API_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-09-2025:generateContent?key="
API_KEY = "" # Replaced by the runtime environment

def clone_repo(repo_url: str) -> str:
    """Clones a public GitHub repository into a temporary directory."""
    if not repo_url.startswith(("http", "https")):
        raise ValueError("Invalid URL format.")
    
    # Generate a directory name from the repo URL
    parsed_url = urlparse(repo_url)
    repo_name = parsed_url.path.strip('/').split('/')[-1].replace('.git', '')
    local_path = os.path.join(TEMP_DIR_BASE, repo_name)

    print(f"Cloning {repo_url} into {local_path}...")
    
    if os.path.exists(local_path):
        shutil.rmtree(local_path)
    
    try:
        # Use git clone with depth 1 for speed
        subprocess.run(['git', 'clone', '--depth', '1', repo_url, local_path], check=True, capture_output=True, text=True)
        print("Cloning successful.")
        return local_path
    except subprocess.CalledProcessError as e:
        print(f"Error cloning repository: {e.stderr}")
        raise RuntimeError(f"Failed to clone repository: {e.stderr.strip()}")
    except Exception as e:
        raise RuntimeError(f"An unexpected error occurred during cloning: {str(e)}")

def generate_file_tree(root_path: str) -> List[Dict[str, Any]]:
    """Traverses the repository and returns a structured representation of files and folders."""
    file_tree = []
    
    # Directories to ignore
    ignore_dirs = ['.git', '__pycache__', 'node_modules', '.idea', '.vscode', 'dist', 'build']
    
    for dirpath, dirnames, filenames in os.walk(root_path, topdown=True):
        # Modify dirnames in place to skip ignored directories
        dirnames[:] = [d for d in dirnames if d not in ignore_dirs]
        
        relative_dirpath = os.path.relpath(dirpath, root_path)
        
        # Determine if this is a directory we care about
        if relative_dirpath == "." or any(d in relative_dirpath for d in ignore_dirs):
            continue
            
        for filename in filenames:
            # Simple file filter (focus on code and docs)
            if filename.endswith(('.py', '.jac', '.md', '.txt', '.json', '.yaml', '.yml', '.js', '.ts', '.html', '.css')):
                full_path = os.path.join(dirpath, filename)
                relative_path = os.path.relpath(full_path, root_path)
                
                # Read content for small files (< 1MB)
                content = None
                try:
                    if os.path.getsize(full_path) < 1024 * 1024:
                         with open(full_path, 'r', encoding='utf-8', errors='ignore') as f:
                            content = f.read()
                    else:
                        content = f"[File too large to read: {os.path.getsize(full_path) / (1024*1024):.2f}MB]"
                except Exception as e:
                    content = f"[Error reading file: {str(e)}]"
                    
                file_tree.append({
                    'path': relative_path,
                    'dir': relative_dirpath,
                    'name': filename,
                    'content': content
                })
                
    return file_tree

def summarize_readme_llm(readme_content: str) -> str:
    """
    Simulates calling the Gemini API to summarize the README content.
    
    In a real implementation, this function would make a POST request to the 
    GEMINI_API_URL.
    """
    if API_KEY:
        # NOTE: This is how a real LLM call would be structured.
        system_prompt = "Act as a documentation specialist. Summarize the following project README into a concise, single-paragraph overview, focusing on the project's purpose and main features. Do not use markdown formatting."
        user_query = f"Summarize this README: \n\n{readme_content[:4000]}..."

        # The actual fetch call structure (simulated for poster generation):
        # payload = {
        #     "contents": [{"parts": [{"text": user_query}]}],
        #     "systemInstruction": {"parts": [{"text": system_prompt}]},
        # }
        # response = await fetch(f"{GEMINI_API_URL}{API_KEY}", method='POST', body=json.dumps(payload))
        # result = await response.json()
        # return result['candidates'][0]['content']['parts'][0]['text']
        
        # Placeholder summary:
        print("Simulating LLM summarization...")
        return f"This project is a Python/Jac application designed to demonstrate a multi-agent system. The main goal is to process complex data and coordinate sub-agents for structured output. (LLM Simulated Summary)"
    else:
        # Fallback if API key is not available
        return f"A concise summary of the project README.md file: {readme_content[:200]}..."

def parse_and_build_ccg(file_path: str, content: str) -> List[Dict[str, str]]:
    """
    Simulates Tree-sitter parsing and Code Context Graph (CCG) generation 
    for a single file.
    
    In a real scenario, this would use Tree-sitter to find definitions and usages.
    """
    ccg_entities = []
    
    if file_path.endswith(('.py', '.jac')):
        # Simplified parsing logic: just find function/class definitions
        
        # Mock dependencies (simulating finding relationships)
        mock_relationships = {
            "main": {"calls": ["setup_db", "run_server"]},
            "run_server": {"calls": ["handle_request"]},
            "User": {"inherits": ["BaseModel"], "composes": ["Address"]},
        }
        
        # Example: Find definitions
        for line in content.split('\n'):
            line = line.strip()
            if line.startswith('def '):
                name = line.split(' ')[1].split('(')[0]
                entity_type = "Function"
                relationships = mock_relationships.get(name, {})
                ccg_entities.append({'name': name, 'type': entity_type, 'relationships': relationships, 'file': file_path})
            elif line.startswith('class '):
                name = line.split(' ')[1].split('(')[0].split(':')[0]
                entity_type = "Class"
                relationships = mock_relationships.get(name, {})
                ccg_entities.append({'name': name, 'type': entity_type, 'relationships': relationships, 'file': file_path})
        
        if not ccg_entities:
            ccg_entities.append({'name': os.path.basename(file_path), 'type': 'Module', 'relationships': {}, 'file': file_path})
            
    return ccg_entities

def generate_markdown_doc(repo_name: str, file_tree: List[Dict[str, Any]], ccg_summary: str, readme_summary: str) -> str:
    """
    Simulates the DocGenie process by assembling data into a structured Markdown string.
    """
    
    md = f"# Codebase Documentation for {repo_name}\n\n"
    md += f"**Generated by Codebase Genius**\n\n"
    
    # 1. Project Overview
    md += "## 1. Project Overview\n\n"
    md += f"**Summary from README:** {readme_summary}\n\n"
    md += "The core logic is implemented as a multi-agent system, coordinating several specialized components (Repo Mapper, Code Analyzer, DocGenie) via a Supervisor (Code Genius).\n\n"
    
    # 2. File Tree
    md += "## 2. Repository Structure\n\n"
    md += "The codebase exhibits the following high-level structure:\n"
    
    # Build simple tree representation
    dirs = set()
    for item in file_tree:
        dirs.add(item['dir'])
        
    for d in sorted(list(dirs)):
        md += f"- **{d}/**\n"
        for item in [f for f in file_tree if f['dir'] == d]:
            md += f"  - `{item['name']}`\n"
    
    md += "\n"
    
    # 3. Code Context Graph (CCG) Summary
    md += "## 3. Code Context Graph (CCG) Summary\n\n"
    md += "The Code Analyzer built a graph capturing relationships (calls, inheritance, composition) between key components.\n\n"
    md += "### Key Relationships:\n"
    md += f"{ccg_summary}\n\n"
    
    # 4. API/Component Reference (Detailed CCG integration)
    md += "## 4. API / Component Reference\n\n"
    md += "The following are the key functions and classes identified in the core files:\n\n"
    
    # Mock data for reference section
    mock_api = [
        {"name": "CodeGenius (Supervisor)", "type": "Agent", "file": "codebase_genius.jac", "desc": "Orchestrates the entire documentation workflow."},
        {"name": "RepoMapper", "type": "Agent", "file": "codebase_genius.jac", "desc": "Handles repository cloning and file structure mapping."},
        {"name": "parse_and_build_ccg", "type": "Function", "file": "genius_helpers.py", "desc": "External Python utility to simulate code analysis and CCG construction."},
        {"name": "User", "type": "Class", "file": "models.py", "desc": "A model class that inherits from BaseModel and contains an Address object."},
    ]
    
    md += "| Name | Type | Source File | Description |\n"
    md += "| :--- | :--- | :--- | :--- |\n"
    for item in mock_api:
        md += f"| `{item['name']}` | {item['type']} | `{item['file']}` | {item['desc']} |\n"

    md += "\n\n---\n*Documentation generated on a mock date.*\n"
    return md

def cleanup(local_path: str):
    """Removes the temporary repository directory."""
    if os.path.exists(local_path):
        print(f"Cleaning up {local_path}...")
        shutil.rmtree(local_path)
    else:
        print(f"Cleanup skipped, path not found: {local_path}")
    
