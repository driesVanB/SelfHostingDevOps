import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { Todo } from './models/todo';
import { TodoService } from './services/todo.service';

@Component({
    selector: 'app-root',
    standalone: true,
    imports: [],
    templateUrl: './app.html',
    styleUrl: './app.css'
})
export class App implements OnInit {

    private todoService = inject(TodoService);

    todos = signal<Todo[]>([]);
    loading = signal(true);
    error = signal<string | null>(null);

    completedCount = computed(() =>
        this.todos().filter(todo => todo.isCompleted).length
    );

    ngOnInit(): void {
        this.loadTodos();
    }

    loadTodos(): void {
        this.loading.set(true);
        this.error.set(null);

        this.todoService.getTodos().subscribe({
            next: todos => {
                this.todos.set(todos);
                this.loading.set(false);
            },
            error: error => {
                console.error(error);
                this.error.set('Taken konden niet geladen worden.');
                this.loading.set(false);
            }
        });
    }

    addTodo(title: string): void {
        const trimmedTitle = title.trim();

        if (!trimmedTitle) {
            return;
        }

        this.todoService.addTodo(trimmedTitle).subscribe({
            next: newTodo => {
                this.todos.update(currentTodos => [
                    ...currentTodos,
                    newTodo
                ]);
            },
            error: error => {
                console.error(error);
                this.error.set('Taak toevoegen is mislukt.');
            }
        });
    }

    toggleTodo(todo: Todo): void {
        this.todoService.updateTodo(
            todo.id,
            !todo.isCompleted
        ).subscribe({
            next: updatedTodo => {
                this.todos.update(currentTodos =>
                    currentTodos.map(currentTodo =>
                        currentTodo.id === updatedTodo.id
                            ? updatedTodo
                            : currentTodo
                    )
                );
            },
            error: error => {
                console.error(error);
                this.error.set('Taak aanpassen is mislukt.');
            }
        });
    }

    deleteTodo(id: number): void {
        this.todoService.deleteTodo(id).subscribe({
            next: () => {
                this.todos.update(currentTodos =>
                    currentTodos.filter(todo => todo.id !== id)
                );
            },
            error: error => {
                console.error(error);
                this.error.set('Taak verwijderen is mislukt.');
            }
        });
    }

    onSubmit(event: SubmitEvent, input: HTMLInputElement): void {
        event.preventDefault();

        this.addTodo(input.value);

        input.value = '';
        input.focus();
    }
}