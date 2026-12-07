import { HttpClient } from '@angular/common/http';
import { inject, Injectable } from '@angular/core';
import { Observable } from 'rxjs';

import { Todo } from '../models/todo';

@Injectable({
    providedIn: 'root'
})
export class TodoService {

    private http = inject(HttpClient);

    getTodos(): Observable<Todo[]> {
        return this.http.get<Todo[]>('/api/todos');
    }

    addTodo(title: string): Observable<Todo> {
        return this.http.post<Todo>('/api/todos', {
            title
        });
    }

    updateTodo(id: number, isCompleted: boolean): Observable<Todo> {
        return this.http.put<Todo>(`/api/todos/${id}`, {
            isCompleted
        });
    }

    deleteTodo(id: number): Observable<void> {
        return this.http.delete<void>(`/api/todos/${id}`);
    }
}