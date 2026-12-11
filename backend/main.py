import os, re, json, uuid
from pathlib import Path
from typing import Optional
import fitz
import sympy as sp
from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from google import genai

DATA = Path(os.getenv("BOOKMATH_DATA", "data"))
BOOKS = DATA / "books"
BOOKS.mkdir(parents=True, exist_ok=True)
API_KEY = os.getenv("GEMINI_API_KEY", "").strip()
MODEL = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
client = genai.Client(api_key=API_KEY) if API_KEY else None

app = FastAPI(title="BookMath AI Backend", version="1.0.0")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_credentials=False,
                   allow_methods=["*"], allow_headers=["*"])

class AskRequest(BaseModel):
    question: str
    book: Optional[str] = None
    mode: str = "tutor"
    language: str = "English and Urdu"

@app.get("/")
def home():
    return {"app":"BookMath AI backend","status":"running","ai_configured":client is not None}

@app.get("/health")
def health():
    return {"status":"ok","ai_configured":client is not None,"model":MODEL}

@app.get("/books")
def list_books():
    items=[]
    for p in sorted(BOOKS.glob("*.pdf")):
        try:
            doc=fitz.open(p)
            items.append({"name":p.name,"pages":len(doc)})
            doc.close()
        except Exception:
            pass
    return {"books":items}

@app.post("/upload")
async def upload_pdf(file: UploadFile = File(...)):
    if not file.filename or not file.filename.lower().endswith(".pdf"):
        raise HTTPException(400,"Please upload a PDF file.")
    raw=await file.read()
    if len(raw)>30*1024*1024:
        raise HTTPException(413,"PDF is too large. Maximum size is 30 MB.")
    try:
        doc=fitz.open(stream=raw,filetype="pdf")
        if doc.page_count==0: raise ValueError("Empty PDF")
        # Verify it is readable; scanned PDFs may have no selectable text.
        text_chars=sum(len(page.get_text()) for page in doc)
        if text_chars < 20:
            raise HTTPException(422,"This PDF appears to be scanned/image-only. Text extraction is not available in this first version.")
    except HTTPException: raise
    except Exception as e: raise HTTPException(400,f"Invalid PDF: {e}")
    safe=re.sub(r"[^A-Za-z0-9._-]+","_",Path(file.filename).name)[:100]
    dest=BOOKS/f"{uuid.uuid4().hex[:8]}_{safe}"
    dest.write_bytes(raw)
    return {"status":"uploaded","book":dest.name,"pages":doc.page_count}

def relevant_book_text(book_name: str, question: str) -> str:
    path=BOOKS / Path(book_name).name
    if not path.exists() or path.suffix.lower()!=".pdf":
        raise HTTPException(404,"Book not found. Upload the PDF first and use its exact filename.")
    doc=fitz.open(path)
    terms={w.lower() for w in re.findall(r"[A-Za-z0-9]{3,}",question)}
    chunks=[]
    for i,page in enumerate(doc):
        txt=page.get_text("text")
        if not txt.strip(): continue
        paragraphs=[x.strip() for x in re.split(r"\n\s*\n",txt) if x.strip()]
        for para in paragraphs:
            words={w.lower() for w in re.findall(r"[A-Za-z0-9]{3,}",para)}
            score=len(terms & words)
            if score: chunks.append((score,i+1,para))
    chunks.sort(key=lambda x:x[0],reverse=True)
    chosen=chunks[:10]
    if not chosen:
        # provide beginning of document to allow general book questions
        for i,page in enumerate(doc):
            txt=page.get_text("text").strip()
            if txt: chosen.append((0,i+1,txt[:1600]))
            if len(chosen)>=4: break
    doc.close()
    return "\n\n".join(f"[Page {pg}] {txt[:1800]}" for _,pg,txt in chosen)[:18000]

@app.post("/ask")
def ask(req: AskRequest):
    if not req.question.strip(): raise HTTPException(400,"Question is required.")
    if client is None:
        raise HTTPException(503,"AI is not configured. Set GEMINI_API_KEY on the backend host; never put the key in the mobile app.")
    context=""
    if req.book:
        context=relevant_book_text(req.book,req.question)
        system=("You are BookMath AI, a patient university-level mathematics tutor. "
                "The student asks about an uploaded textbook. Base factual claims on the supplied book excerpts. "
                "Cite page numbers like (Book page 12). If the answer is not in the excerpts, say clearly that you could not find it in the selected book; you may then give a separately labelled general explanation. "
                "Explain step by step, define symbols, check calculations, and use simple English with helpful Roman Urdu where appropriate.")
    else:
        system=("You are BookMath AI, a careful mathematics tutor for a university student. "
                "Explain step by step in simple English and helpful Roman Urdu. "
                "Show formulas, substitutions, and final answer. If uncertain, say so.")
    prompt=f"{system}\n\nRequested language: {req.language}\nMode: {req.mode}\n"
    if context: prompt+=f"\nSELECTED TEXTBOOK EXCERPTS:\n{context}\n"
    prompt+=f"\nSTUDENT QUESTION:\n{req.question}\n\nGive a clear, structured answer."
    try:
        response=client.models.generate_content(model=MODEL,contents=prompt)
        answer=(response.text or "").strip()
        if not answer: raise RuntimeError("Empty response from AI model")
        return {"answer":answer,"book":req.book,"model":MODEL}
    except Exception as e:
        raise HTTPException(502,f"AI request failed: {str(e)[:500]}")

@app.post("/solve")
def solve(payload: dict):
    expression=str(payload.get("expression","")).strip()
    if not expression: raise HTTPException(400,"Expression is required.")
    x=sp.Symbol("x")
    try:
        # Only parse mathematical expressions; do not use eval.
        expr=sp.sympify(expression,locals={"x":x,"sin":sp.sin,"cos":sp.cos,"tan":sp.tan,"sqrt":sp.sqrt,"pi":sp.pi,"E":sp.E})
        op=payload.get("operation","simplify")
        if op=="differentiate": result=sp.diff(expr,x)
        elif op=="integrate": result=sp.integrate(expr,x)
        elif op=="factor": result=sp.factor(expr)
        elif op=="expand": result=sp.expand(expr)
        elif op=="solve": result=sp.solve(expr,x)
        else: result=sp.simplify(expr)
        return {"result":str(result),"status":"success","operation":op}
    except Exception as e: raise HTTPException(400,f"Could not solve expression: {e}")
